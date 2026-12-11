import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// 스캔 이미지의 기울기를 바로잡는다(스캐너 본체 버튼 스캔의 자동 보정과 같은 효과).
/// 글자 줄이 수평일 때 가로 줄 단위 어두운 점 분포가 가장 뾰족해지는 각도를 찾아 그만큼 회전한다.
class Deskewer {
  Deskewer._();

  static const int _analysisLongSide = 800;
  static const double _maxAngle = 7; // ±7도 안의 기울기만 보정
  static const double _minAngle = 0.25; // 이보다 작으면 그대로 둔다

  /// [path] 파일을 제자리에서 보정한다. 실패하면 원본을 그대로 둔다. 별도 isolate 에서 실행.
  static Future<void> deskewFile(String path) async {
    try {
      await compute(_deskewEntry, path);
    } catch (_) {}
  }

  static Future<void> deskewAll(List<String> paths) async {
    for (final p in paths) {
      await deskewFile(p);
    }
  }

  static void _deskewEntry(String path) {
    final file = File(path);
    final out = deskewBytes(file.readAsBytesSync());
    if (out != null) file.writeAsBytesSync(out);
  }

  /// 보정이 필요 없거나 판단이 어려우면 null, 아니면 보정된 JPEG 바이트.
  @visibleForTesting
  static Uint8List? deskewBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final angle = estimateAngle(decoded);
    if (angle.abs() < _minAngle) return null;
    final rotated = _rotate(decoded, angle);
    return Uint8List.fromList(img.encodeJpg(rotated, quality: 95));
  }

  /// 반시계 방향이 +인 기울기(도). 글자 줄이 이 각도만큼 시계 방향으로 기울어 있다고 보고 반대로 돌리면 바르게 된다.
  @visibleForTesting
  static double estimateAngle(img.Image src) {
    final long = math.max(src.width, src.height);
    final small = long > _analysisLongSide
        ? img.copyResize(src,
            width: src.width >= src.height ? _analysisLongSide : null,
            height: src.width >= src.height ? null : _analysisLongSide)
        : src;
    final gray = img.grayscale(small);
    final w = gray.width, h = gray.height;

    var sum = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        sum += gray.getPixel(x, y).r.toInt();
      }
    }
    final threshold = (sum / (w * h)) * 0.8;

    // 가장자리 그림자/스캐너 테두리는 제외(가운데 90%)
    final xs = <int>[], ys = <int>[];
    final mx = (w * 0.05).round(), my = (h * 0.05).round();
    for (var y = my; y < h - my; y++) {
      for (var x = mx; x < w - mx; x++) {
        if (gray.getPixel(x, y).r < threshold) {
          xs.add(x);
          ys.add(y);
        }
      }
    }
    if (xs.length < 200) return 0; // 글자가 거의 없으면 판단하지 않는다

    double score(double deg) {
      final rad = deg * math.pi / 180;
      final c = math.cos(rad), s = math.sin(rad);
      final bins = List<int>.filled(h * 2 + 2, 0);
      for (var i = 0; i < xs.length; i++) {
        final yy = (ys[i] * c - xs[i] * s).round() + h;
        if (yy >= 0 && yy < bins.length) bins[yy]++;
      }
      var sq = 0.0;
      for (final b in bins) {
        sq += b.toDouble() * b;
      }
      return sq;
    }

    var best = 0.0, bestScore = score(0);
    for (var a = -_maxAngle; a <= _maxAngle; a += 0.5) {
      final sc = score(a);
      if (sc > bestScore) {
        bestScore = sc;
        best = a;
      }
    }
    final center = best;
    for (var a = center - 0.5; a <= center + 0.5; a += 0.1) {
      final sc = score(a);
      if (sc > bestScore) {
        bestScore = sc;
        best = a;
      }
    }
    // 0도와 점수 차이가 작으면 우연한 흔들림으로 보고 보정하지 않는다.
    if (bestScore < score(0) * 1.03) return 0;
    return best;
  }

  /// 중심 기준 회전(캔버스 크기 유지, 빈 곳은 흰색). deg 는 estimateAngle 과 같은 부호 규칙.
  static img.Image _rotate(img.Image src, double deg) {
    final w = src.width, h = src.height;
    final rad = deg * math.pi / 180;
    final c = math.cos(rad), s = math.sin(rad);
    final cx = (w - 1) / 2, cy = (h - 1) / 2;
    final out = img.Image(width: w, height: h, numChannels: 3);
    img.fill(out, color: img.ColorRgb8(255, 255, 255));
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        // 분석에서 y' = y*cos - x*sin 이 수평이 되는 각도이므로, 출력 좌표 -> 원본 좌표는 같은 각도의 회전.
        final dx = x - cx, dy = y - cy;
        final sx = dx * c - dy * s + cx;
        final sy = dx * s + dy * c + cy;
        final ix = sx.floor(), iy = sy.floor();
        if (ix < 0 || iy < 0 || ix >= w - 1 || iy >= h - 1) continue;
        final fx = sx - ix, fy = sy - iy;
        final p00 = src.getPixel(ix, iy), p10 = src.getPixel(ix + 1, iy);
        final p01 = src.getPixel(ix, iy + 1), p11 = src.getPixel(ix + 1, iy + 1);
        num mix(num a, num b, num c2, num d) =>
            (a * (1 - fx) + b * fx) * (1 - fy) + (c2 * (1 - fx) + d * fx) * fy;
        out.setPixelRgb(
          x,
          y,
          mix(p00.r, p10.r, p01.r, p11.r).round(),
          mix(p00.g, p10.g, p01.g, p11.g).round(),
          mix(p00.b, p10.b, p01.b, p11.b).round(),
        );
      }
    }
    return out;
  }
}
