import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'doc_vision.dart';

class DocProcessResult {
  final String path;
  final double sharpness;
  const DocProcessResult(this.path, this.sharpness);
}

/// 촬영한 사진을 문서 영역만 잘라 반듯하게 펴고(원근 보정), 그림자를 은은하게 걷어 글자를 또렷하게 만든다.
/// 글자 주변 후광이 생기지 않도록 배경 추정 블록을 크게 잡고, 대비는 부드럽게 늘린다.
class DocProcessor {
  DocProcessor._();

  static const int _outLongSide = 2600;

  /// [quad] 는 똑바로 세운 화면 기준 정규화 모서리(없으면 전체 사진을 그대로 보정).
  /// 결과는 [path] 옆 새 JPEG 파일로 저장한다. 실패하면 null.
  static Future<DocProcessResult?> process(String path, DocQuad? quad) async {
    try {
      final r = await compute(_entry, <String, Object?>{'path': path, 'quad': quad?.p});
      if (r == null) return null;
      return DocProcessResult(r['path'] as String, (r['sharp'] as num).toDouble());
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?>? _entry(Map<String, Object?> m) {
    final path = m['path'] as String;
    final qp = (m['quad'] as List?)?.cast<double>();
    var im = img.decodeImage(File(path).readAsBytesSync());
    if (im == null) return null;
    im = img.bakeOrientation(im);
    final sw = im.width, sh = im.height;

    // 회색조 원본
    final src = Uint8List(sw * sh);
    for (var y = 0; y < sh; y++) {
      for (var x = 0; x < sw; x++) {
        final p = im.getPixel(x, y);
        src[y * sw + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
      }
    }
    im = null;

    Uint8List gray;
    int w, h;
    if (qp != null) {
      final q = [for (var i = 0; i < 8; i++) (i.isEven ? qp[i] * sw : qp[i] * sh)];
      double len(int a, int b) => math.sqrt(math.pow(q[a * 2] - q[b * 2], 2) + math.pow(q[a * 2 + 1] - q[b * 2 + 1], 2));
      var ow = (len(0, 1) + len(3, 2)) / 2;
      var oh = (len(0, 3) + len(1, 2)) / 2;
      final scale = math.min(1.0, _outLongSide / math.max(ow, oh));
      w = math.max(16, (ow * scale).round());
      h = math.max(16, (oh * scale).round());
      final warped = _warp(src, sw, sh, q, w, h);
      if (warped == null) {
        gray = src;
        w = sw;
        h = sh;
      } else {
        gray = warped;
      }
    } else {
      gray = src;
      w = sw;
      h = sh;
      final long = math.max(w, h);
      if (long > _outLongSide) {
        final s = _outLongSide / long;
        final nw = (w * s).round(), nh = (h * s).round();
        gray = _resize(src, w, h, nw, nh);
        w = nw;
        h = nh;
      }
    }

    final flat = _flatten(gray, w, h);
    final sharp = _sharpen(flat, w, h);
    final score = DocVision.sharpness(sharp, w, w, h, patch: math.max(32, w ~/ 40));

    final out = img.Image(width: w, height: h, numChannels: 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final v = sharp[y * w + x];
        out.setPixelRgb(x, y, v, v, v);
      }
    }
    final outPath = '${path.substring(0, path.lastIndexOf('.') < 0 ? path.length : path.lastIndexOf('.'))}_doc.jpg';
    File(outPath).writeAsBytesSync(img.encodeJpg(out, quality: 92));
    return {'path': outPath, 'sharp': score};
  }

  /// 사각형(q: x0,y0..x3,y3 픽셀) 안쪽을 w x h 로 편다(호모그래피 + 쌍선형 보간).
  static Uint8List? _warp(Uint8List s, int sw, int sh, List<double> q, int w, int h) {
    final x0 = q[0], y0 = q[1], x1 = q[2], y1 = q[3], x2 = q[4], y2 = q[5], x3 = q[6], y3 = q[7];
    final dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3;
    final dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3;
    final den = dx1 * dy2 - dy1 * dx2;
    if (den.abs() < 1e-9) return null;
    final g = (dx3 * dy2 - dy3 * dx2) / den;
    final hh = (dx1 * dy3 - dy1 * dx3) / den;
    final a = x1 - x0 + g * x1, b = x3 - x0 + hh * x3, c = x0;
    final d = y1 - y0 + g * y1, e = y3 - y0 + hh * y3, f = y0;
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final v = (y + 0.5) / h;
      for (var x = 0; x < w; x++) {
        final u = (x + 0.5) / w;
        final dd = g * u + hh * v + 1;
        if (dd.abs() < 1e-9) continue;
        final fx = (a * u + b * v + c) / dd - 0.5, fy = (d * u + e * v + f) / dd - 0.5;
        out[y * w + x] = _bilinear(s, sw, sh, fx, fy);
      }
    }
    return out;
  }

  static int _bilinear(Uint8List s, int sw, int sh, double fx, double fy) {
    final xi = fx.floor(), yi = fy.floor();
    final tx = fx - xi, ty = fy - yi;
    int px(int x, int y) => s[y.clamp(0, sh - 1) * sw + x.clamp(0, sw - 1)];
    final top = px(xi, yi) * (1 - tx) + px(xi + 1, yi) * tx;
    final bot = px(xi, yi + 1) * (1 - tx) + px(xi + 1, yi + 1) * tx;
    return (top * (1 - ty) + bot * ty).round().clamp(0, 255);
  }

  static Uint8List _resize(Uint8List s, int sw, int sh, int w, int h) {
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final fy = (y + 0.5) * sh / h - 0.5;
      for (var x = 0; x < w; x++) {
        out[y * w + x] = _bilinear(s, sw, sh, (x + 0.5) * sw / w - 0.5, fy);
      }
    }
    return out;
  }

  /// 종이 밝기(배경)를 큰 블록으로 추정해 나눈다(그림자 제거). 블록을 크게 잡고 여러 번 부드럽게 해 글자 주변 후광을 막는다.
  /// 대비는 부드럽게만 늘려 가는 글자가 사라지지 않게 한다.
  static Uint8List _flatten(Uint8List g, int w, int h) {
    final block = math.max(48, w ~/ 14);
    final gw = (w + block - 1) ~/ block, gh = (h + block - 1) ~/ block;
    var grid = List<double>.filled(gw * gh, 0);
    for (var by = 0; by < gh; by++) {
      for (var bx = 0; bx < gw; bx++) {
        final hist = List<int>.filled(256, 0);
        var n = 0;
        final y1 = math.min((by + 1) * block, h), x1 = math.min((bx + 1) * block, w);
        for (var y = by * block; y < y1; y += 3) {
          for (var x = bx * block; x < x1; x += 3) {
            hist[g[y * w + x]]++;
            n++;
          }
        }
        // 상위 10% 밝기(글자 잉크 영향 배제)
        var acc = 0, v = 255;
        final target = (n * 0.10).round();
        for (var i = 255; i >= 0; i--) {
          acc += hist[i];
          if (acc >= target) {
            v = i;
            break;
          }
        }
        grid[by * gw + bx] = v.toDouble();
      }
    }
    for (var pass = 0; pass < 3; pass++) {
      final next = List<double>.filled(gw * gh, 0);
      for (var by = 0; by < gh; by++) {
        for (var bx = 0; bx < gw; bx++) {
          var s = 0.0;
          var n = 0;
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              final yy = by + dy, xx = bx + dx;
              if (yy < 0 || xx < 0 || yy >= gh || xx >= gw) continue;
              s += grid[yy * gw + xx];
              n++;
            }
          }
          next[by * gw + bx] = s / n;
        }
      }
      grid = next;
    }

    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final gy = (y + 0.5) / block - 0.5;
      final ya = gy.floor();
      final y0 = ya.clamp(0, gh - 1), y1 = (ya + 1).clamp(0, gh - 1);
      final fy = gy - ya;
      for (var x = 0; x < w; x++) {
        final gx = (x + 0.5) / block - 0.5;
        final xa = gx.floor();
        final x0 = xa.clamp(0, gw - 1), x1 = (xa + 1).clamp(0, gw - 1);
        final fx = gx - xa;
        final top = grid[y0 * gw + x0] * (1 - fx) + grid[y0 * gw + x1] * fx;
        final bot = grid[y1 * gw + x0] * (1 - fx) + grid[y1 * gw + x1] * fx;
        final bg = math.max(top * (1 - fy) + bot * fy, 80.0);
        var v = g[y * w + x] * 250.0 / bg; // 종이 → 약 250
        // 부드러운 대비: 40 이하는 검정, 230 이상은 흰색, 사이는 선형(감마 약간)
        v = (v - 40) / (230 - 40);
        v = v <= 0 ? 0 : (v >= 1 ? 1 : math.pow(v, 1.15).toDouble());
        out[y * w + x] = (v * 255).round();
      }
    }
    return out;
  }

  /// 약한 언샤프(3x3) - 글자 윤곽만 살짝 또렷하게.
  static Uint8List _sharpen(Uint8List s, int w, int h) {
    final out = Uint8List.fromList(s);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final v = 5 * s[i] - s[i - 1] - s[i + 1] - s[i - w] - s[i + w];
        final mixed = s[i] + (v - s[i]) * 0.5; // 효과 50%
        out[i] = mixed <= 0 ? 0 : (mixed >= 255 ? 255 : mixed.round());
      }
    }
    return out;
  }
}
