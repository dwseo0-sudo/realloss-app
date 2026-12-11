import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/api_client.dart';
import '../core/doc_processor.dart';
import '../core/doc_vision.dart';

class DocCameraResult {
  final List<String> paths;
  final bool failed; // 카메라를 열지 못함(권한 거부 등) -> 호출한 쪽이 기존 방식으로 대체
  const DocCameraResult(this.paths, {this.failed = false});
}

/// 서류 촬영 화면: 문서 테두리를 실시간으로 찾아 녹색으로 보여 주고, 초점이 맞고 화면이 안정되면 자동 촬영한다.
/// 촬영한 사진은 문서 영역만 잘라 반듯하게 펴서 보정한다. 여러 장을 연속으로 찍고 '완료'로 돌아간다.
class DocCameraScreen extends StatefulWidget {
  const DocCameraScreen({super.key});

  static Future<DocCameraResult> open(BuildContext context) async {
    final r = await Navigator.of(context).push<DocCameraResult>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const DocCameraScreen()),
    );
    return r ?? const DocCameraResult([]);
  }

  @override
  State<DocCameraScreen> createState() => _DocCameraScreenState();
}

class _DocCameraScreenState extends State<DocCameraScreen> {
  // ---- 조정용 상수(실기기 테스트로 맞춘다. 화면 왼쪽 아래에 현재 선명도 값이 표시된다) ----
  static const double _liveMinSharp = 150; // 실시간(원본 프레임) 선명도가 이 값 이상이어야 자동 촬영
  static const double _finalMinSharp = 40; // 촬영 후 결과물 선명도가 이 값 미만이면 재촬영 안내
  static const int _stableFrames = 3; // 문서가 이 횟수 연속으로 거의 안 움직여야 자동 촬영
  static const double _stableShift = 0.015; // 모서리 이동 허용(화면 비율)
  static const ResolutionPreset _preset = ResolutionPreset.max; // 화면이 느리면 ultraHigh 로 낮춘다

  CameraController? _ctrl;
  int _rotation = 90;
  bool _ready = false;
  bool _busy = false; // 프레임 분석 중
  bool _capturing = false;
  bool _processing = false;
  bool _auto = false; // 기본 꺼짐. 서버(포털 > 시스템 운영 설정 > 업로드 정책)에서 켜면 그 값으로 덮어쓴다.
  bool _autoTouched = false; // 사용자가 직접 바꾸면 서버 값으로 되돌리지 않는다
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFocus = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastShot = DateTime.fromMillisecondsSinceEpoch(0);

  DocQuad? _quad;
  DocQuad? _prevQuad;
  int _stable = 0;
  double _sharp = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    unawaited(_loadAutoConfig());
    _init();
  }

  /// 포털에서 정한 자동 촬영 기본값을 읽는다. 실패하면 꺼짐 그대로.
  Future<void> _loadAutoConfig() async {
    try {
      final res = await http.get(Uri.parse('${ApiConfig.baseUrl}/api/app-config/camera')).timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) return;
      final m = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (mounted && !_autoTouched) setState(() => _auto = m['autoCapture'] == true);
    } catch (_) {}
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('none', 'no camera');
      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      _rotation = cam.sensorOrientation;
      final c = CameraController(
        cam,
        _preset,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await c.initialize();
      try {
        await c.setFlashMode(FlashMode.off);
        await c.setFocusMode(FocusMode.auto);
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      _ctrl = c;
      await c.startImageStream(_onFrame);
      setState(() => _ready = true);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(const DocCameraResult([], failed: true));
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    final c = _ctrl;
    _ctrl = null;
    if (c != null) {
      () async {
        try {
          if (c.value.isStreamingImages) await c.stopImageStream();
        } catch (_) {}
        await c.dispose();
      }();
    }
    super.dispose();
  }

  // ---------------- 프레임 분석 ----------------

  void _onFrame(CameraImage ci) {
    if (_busy || _capturing || _processing) return;
    final now = DateTime.now();
    if (now.difference(_lastFrame).inMilliseconds < 250) return;
    _lastFrame = now;
    _busy = true;
    try {
      _analyze(ci);
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  void _analyze(CameraImage ci) {
    final plane = ci.planes[0];
    final bytes = plane.bytes;
    final stride = plane.bytesPerRow;
    final bgra = ci.format.group == ImageFormatGroup.bgra8888;
    final pstep = bgra ? 4 : 1, off = bgra ? 1 : 0;
    final srcW = ci.width, srcH = ci.height;
    final rot = _rotation;
    final swap = rot == 90 || rot == 270;
    final upW = swap ? srcH : srcW, upH = swap ? srcW : srcH;
    final step = math.max(1, (math.max(upW, upH) / 260).ceil());
    final sw = upW ~/ step, sh = upH ~/ step;
    final small = Uint8List(sw * sh);
    final chroma = Uint8List(sw * sh); // 색이 진한 정도(0=무채색). 흰 종이와 유색 바닥을 가른다.
    final hasUv = !bgra && ci.planes.length >= 3;
    final uPlane = hasUv ? ci.planes[1] : null, vPlane = hasUv ? ci.planes[2] : null;
    for (var v = 0; v < sh; v++) {
      for (var u = 0; u < sw; u++) {
        final uu = u * step, vv = v * step;
        int sx, sy;
        switch (rot) {
          case 90:
            sx = vv;
            sy = srcH - 1 - uu;
            break;
          case 270:
            sx = srcW - 1 - vv;
            sy = uu;
            break;
          case 180:
            sx = srcW - 1 - uu;
            sy = srcH - 1 - vv;
            break;
          default:
            sx = uu;
            sy = vv;
        }
        small[v * sw + u] = bytes[sy * stride + sx * pstep + off];
        if (bgra) {
          final i = sy * stride + sx * 4;
          final b = bytes[i], g = bytes[i + 1], r = bytes[i + 2];
          final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
          chroma[v * sw + u] = ((mx - mn) * 0.5).round();
        } else if (uPlane != null && vPlane != null) {
          final ui = (sy >> 1) * uPlane.bytesPerRow + (sx >> 1) * (uPlane.bytesPerPixel ?? 1);
          final vi = (sy >> 1) * vPlane.bytesPerRow + (sx >> 1) * (vPlane.bytesPerPixel ?? 1);
          if (ui < uPlane.bytes.length && vi < vPlane.bytes.length) {
            final cv = (uPlane.bytes[ui] - 128).abs() + (vPlane.bytes[vi] - 128).abs();
            chroma[v * sw + u] = cv > 255 ? 255 : cv;
          }
        }
      }
    }

    final q = DocVision.detect(small, sw, sh, chroma: (bgra || hasUv) ? chroma : null);

    // 선명도: 원본 프레임에서 문서 영역(없으면 가운데 영역)을 잰다.
    double nx0 = 0.2, ny0 = 0.2, nx1 = 0.8, ny1 = 0.8;
    if (q != null) {
      final xs = [q.p[0], q.p[2], q.p[4], q.p[6]], ys = [q.p[1], q.p[3], q.p[5], q.p[7]];
      nx0 = xs.reduce(math.min);
      nx1 = xs.reduce(math.max);
      ny0 = ys.reduce(math.min);
      ny1 = ys.reduce(math.max);
    }
    // 똑바로 세운 좌표 -> 원본 프레임 좌표
    List<double> toSrc(double u, double v) {
      switch (rot) {
        case 90:
          return [v, 1 - u];
        case 270:
          return [1 - v, u];
        case 180:
          return [1 - u, 1 - v];
        default:
          return [u, v];
      }
    }

    final a = toSrc(nx0, ny0), b = toSrc(nx1, ny1);
    final sharp = DocVision.sharpness(
      bytes,
      stride,
      srcW,
      srcH,
      x0: math.min(a[0], b[0]),
      y0: math.min(a[1], b[1]),
      x1: math.max(a[0], b[0]),
      y1: math.max(a[1], b[1]),
      pixelStep: pstep,
      offset: off,
      patch: math.max(32, math.max(srcW, srcH) ~/ 40),
    );

    var stable = 0;
    if (q != null && _prevQuad != null && q.maxShift(_prevQuad!) < _stableShift) {
      stable = _stable + 1;
    }
    _prevQuad = q;
    if (!mounted) return;
    setState(() {
      _quad = q;
      _sharp = sharp;
      _stable = stable;
    });

    if (q != null) _maybeFocus(q);

    if (_auto && q != null && stable >= _stableFrames && sharp >= _liveMinSharp &&
        DateTime.now().difference(_lastShot).inMilliseconds > 2000) {
      unawaited(_capture());
    }
  }

  void _maybeFocus(DocQuad q) {
    final now = DateTime.now();
    if (now.difference(_lastFocus).inMilliseconds < 1800) return;
    _lastFocus = now;
    final c = _ctrl;
    if (c == null) return;
    () async {
      try {
        await c.setFocusPoint(Offset(q.cx.clamp(0.05, 0.95), q.cy.clamp(0.05, 0.95)));
        await c.setExposurePoint(Offset(q.cx.clamp(0.05, 0.95), q.cy.clamp(0.05, 0.95)));
      } catch (_) {}
    }();
  }

  Future<void> _tapFocus(TapDownDetails d, Size box) async {
    final c = _ctrl;
    if (c == null) return;
    try {
      await c.setFocusPoint(Offset(d.localPosition.dx / box.width, d.localPosition.dy / box.height));
    } catch (_) {}
  }

  // ---------------- 촬영 ----------------

  Future<void> _capture() async {
    final c = _ctrl;
    if (c == null || _capturing || _processing) return;
    _capturing = true;
    _lastShot = DateTime.now();
    final quad = _quad;
    var finished = false;
    try {
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {}
      final shot = await c.takePicture();
      if (!mounted) return;
      setState(() => _processing = true);
      final r = await DocProcessor.process(shot.path, quad);
      if (!mounted) return;
      setState(() => _processing = false);

      var use = r?.path ?? shot.path;
      if (r != null && r.sharpness < _finalMinSharp) {
        final keep = await _askBlurry(r.sharpness);
        if (!keep) {
          try {
            File(r.path).deleteSync();
          } catch (_) {}
          use = '';
        }
      }
      if (use.isNotEmpty) {
        // 한 장 촬영이 끝나면 바로 닫고 첨부 화면으로 돌아간다(더 찍으려면 첨부 화면의 + 버튼).
        finished = true;
        if (mounted) Navigator.of(context).pop(DocCameraResult([use]));
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _processing = false);
    } finally {
      _capturing = false;
      _stable = 0;
      _prevQuad = null;
      if (!finished && mounted && _ctrl != null) {
        try {
          await _ctrl!.startImageStream(_onFrame);
        } catch (_) {}
      }
    }
  }

  Future<bool> _askBlurry(double score) async {
    final r = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('사진이 흐립니다'),
        content: Text('글자가 흐려서 보험사에서 판독하기 어려울 수 있어요.\n초점이 맞을 때까지 잠시 기다린 뒤 다시 촬영해 주세요. (선명도 ${score.toStringAsFixed(0)})'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('그대로 사용')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('다시 촬영')),
        ],
      ),
    );
    return r ?? false;
  }

  // ---------------- 화면 ----------------

  /// 세로 화면에 맞춘 미리보기. 컨트롤러가 알려 주는 비율(가로)을 쓰지 않고, 미리보기 크기에서 세로 비율을 직접 계산해
  /// 화면에 통째로(잘림 없이) 보여 준다. 녹색 영역과 터치 초점도 같은 좌표계에서 그린다.
  Widget _buildPreviewArea(CameraController c) {
    final ps = c.value.previewSize ?? const Size(1440, 1080);
    final pw = math.min(ps.width, ps.height), ph = math.max(ps.width, ps.height);
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: pw,
        height: ph,
        child: GestureDetector(
          onTapDown: (d) => _tapFocus(d, Size(pw, ph)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              c.buildPreview(),
              CustomPaint(painter: _QuadPainter(_quad, _sharp >= _liveMinSharp)),
              Positioned(
                left: 12,
                bottom: 12,
                child: Text('선명도 ${_sharp.toStringAsFixed(0)}', style: const TextStyle(color: Colors.white70, fontSize: 28)),
              ),
              if (_processing) const ColoredBox(color: Colors.black45, child: Center(child: CircularProgressIndicator())),
            ],
          ),
        ),
      ),
    );
  }

  String get _status {
    if (_processing) return '서류를 보정하는 중…';
    if (_quad == null) return '서류 전체가 보이도록 책상 위에 놓고 비춰 주세요';
    if (_sharp < _liveMinSharp) return '초점을 맞추는 중… 서류에 조금 더 가까이/멀리 해 보세요';
    if (_stable < _stableFrames) return '흔들리지 않게 잠시만 유지해 주세요';
    return _auto ? '선명합니다. 촬영합니다' : '선명합니다. 촬영 버튼을 눌러 주세요';
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    final ok = _ready && c != null && c.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(const DocCameraResult([])),
                  ),
                  Expanded(
                    child: Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ok ? _buildPreviewArea(c) : const CircularProgressIndicator(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: 88,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(value: _auto, onChanged: (v) => setState(() {
                          _auto = v;
                          _autoTouched = true;
                        })),
                        const Text('자동 촬영', style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: ok && !_processing ? _capture : null,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: Colors.white54, width: 5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 88),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  final DocQuad? q;
  final bool sharp;
  _QuadPainter(this.q, this.sharp);

  @override
  void paint(Canvas canvas, Size size) {
    final quad = q;
    if (quad == null) return;
    final path = Path()..moveTo(quad.p[0] * size.width, quad.p[1] * size.height);
    for (var i = 1; i < 4; i++) {
      path.lineTo(quad.p[i * 2] * size.width, quad.p[i * 2 + 1] * size.height);
    }
    path.close();
    final color = sharp ? const Color(0xFF2EC4A0) : const Color(0xFFFFB020);
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.28));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _QuadPainter old) => old.q != q || old.sharp != sharp;
}
