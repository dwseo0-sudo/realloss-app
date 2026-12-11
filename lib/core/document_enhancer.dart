import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'deskew.dart';

/// 모바일 사진 촬영본을 팩스로 보내기 좋은 서류 이미지로 다듬는다(스캐너 '문서' 모드와 비슷한 효과).
///  1) 사진에 기록된 방향(EXIF)대로 바로 세운다.
///  2) 어두운 책상 위의 밝은 종이 영역만 잘라낸다(뚜렷하게 구분될 때만).
///  3) 조명 그림자와 배경을 걷어 내 종이는 흰색, 글자는 선명하게 만든다.
///  4) 약간 기운 글줄을 바로잡는다.
/// 어느 단계든 판단이 어렵거나 실패하면 원본을 그대로 둔다. 화면을 막지 않도록 별도 isolate 에서 실행한다.
/// 글자가 가로세로 어느 쪽인지(90도/180도 뒤집힘)는 판단하지 않는다.
class DocumentEnhancer {
  DocumentEnhancer._();

  static const int _maxLongSide = 2400; // 처리용 긴 변(원본이 더 크면 줄인다). 작은 글자 보존을 위해 크게 유지
  static const int _block = 32; // 배경(종이 밝기) 추정 블록 크기(px)
  static const int _levelLow = 70; // 이 밝기 이하는 글자로 보고 어둡게
  static const int _levelHigh = 225; // 이 밝기 이상은 종이로 보고 흰색으로

  /// [path] 사진을 제자리에서 보정한다. 실패하거나 시간이 오래 걸리면 원본을 그대로 둔다.
  static Future<void> enhanceFile(String path) async {
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();
      final out = await compute(_enhanceEntry, bytes).timeout(const Duration(seconds: 40));
      if (out != null) await file.writeAsBytes(out);
    } catch (_) {}
  }

  static Uint8List? _enhanceEntry(Uint8List bytes) => enhanceBytes(bytes);

  /// 보정된 JPEG 바이트. 처리할 수 없으면 null.
  @visibleForTesting
  static Uint8List? enhanceBytes(Uint8List bytes) {
    var im = img.decodeImage(bytes);
    if (im == null) return null;
    im = img.bakeOrientation(im);

    final long = math.max(im.width, im.height);
    if (long > _maxLongSide) {
      im = img.copyResize(
        im,
        width: im.width >= im.height ? _maxLongSide : null,
        height: im.width >= im.height ? null : _maxLongSide,
      );
    }

    var w = im.width, h = im.height;
    var gray = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = im.getPixel(x, y);
        final v = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round();
        gray[y * w + x] = v > 255 ? 255 : v;
      }
    }

    // 2) 종이 영역 자르기
    final box = _paperBox(gray, w, h);
    if (box != null) {
      final cx = box[0], cy = box[1], cw = box[2], ch = box[3];
      final cropped = Uint8List(cw * ch);
      for (var y = 0; y < ch; y++) {
        final src = (cy + y) * w + cx;
        cropped.setRange(y * cw, y * cw + cw, gray, src);
      }
      gray = cropped;
      w = cw;
      h = ch;
    }

    // 3) 배경/그림자 제거 + 대비
    final flat = _flatten(gray, w, h);
    final out = img.Image(width: w, height: h, numChannels: 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final v = flat[y * w + x];
        out.setPixelRgb(x, y, v, v, v);
      }
    }
    final encoded = Uint8List.fromList(img.encodeJpg(out, quality: 95));

    // 4) 기울기 보정
    // ignore: invalid_use_of_visible_for_testing_member
    final deskewed = Deskewer.deskewBytes(encoded);
    return deskewed ?? encoded;
  }

  /// 어두운 배경 위의 밝은 종이 영역 [x, y, 너비, 높이]. 뚜렷하게 구분되지 않으면 null(자르지 않는다).
  static List<int>? _paperBox(Uint8List g, int w, int h) {
    const step = 4;
    final hist = List<int>.filled(256, 0);
    var total = 0;
    for (var y = 0; y < h; y += step) {
      for (var x = 0; x < w; x += step) {
        hist[g[y * w + x]]++;
        total++;
      }
    }
    final t = _otsu(hist, total);
    if (t < 70 || t > 200) return null; // 밝은 종이/어두운 배경 구분이 뚜렷하지 않음

    final rowCount = List<int>.filled(h, 0);
    final colCount = List<int>.filled(w, 0);
    for (var y = 0; y < h; y += step) {
      for (var x = 0; x < w; x += step) {
        if (g[y * w + x] > t) {
          rowCount[y]++;
          colCount[x]++;
        }
      }
    }
    final rowSamples = (w + step - 1) ~/ step;
    final colSamples = (h + step - 1) ~/ step;
    int? top, bottom, left, right;
    for (var y = 0; y < h; y += step) {
      if (rowCount[y] >= rowSamples * 0.4) {
        top ??= y;
        bottom = y;
      }
    }
    for (var x = 0; x < w; x += step) {
      if (colCount[x] >= colSamples * 0.4) {
        left ??= x;
        right = x;
      }
    }
    if (top == null || bottom == null || left == null || right == null) return null;
    final bw = right - left, bh = bottom - top;
    if (bw <= 0 || bh <= 0) return null;
    if (bw * bh < w * h * 0.25) return null; // 너무 작게 잡히면 오판으로 보고 자르지 않는다
    if (bw > w * 0.97 && bh > h * 0.97) return null; // 이미 종이가 화면을 채움
    final inset = (math.min(bw, bh) * 0.01).round();
    return [left + inset, top + inset, bw - 2 * inset, bh - 2 * inset];
  }

  static int _otsu(List<int> hist, int total) {
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0, maxVar = 0.0;
    var wB = 0, thr = 0;
    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final v = wB.toDouble() * wF * (mB - mF) * (mB - mF);
      if (v > maxVar) {
        maxVar = v;
        thr = t;
      }
    }
    return thr;
  }

  /// 종이 밝기(배경)를 블록 단위로 추정해 나누고(그림자 제거), 밝기 구간을 늘려 글자는 진하게 종이는 흰색으로 만든다.
  static Uint8List _flatten(Uint8List g, int w, int h) {
    final gw = (w + _block - 1) ~/ _block, gh = (h + _block - 1) ~/ _block;
    var grid = List<double>.filled(gw * gh, 0);
    for (var by = 0; by < gh; by++) {
      for (var bx = 0; bx < gw; bx++) {
        var m = 0;
        final y1 = math.min((by + 1) * _block, h), x1 = math.min((bx + 1) * _block, w);
        for (var y = by * _block; y < y1; y += 2) {
          for (var x = bx * _block; x < x1; x += 2) {
            final v = g[y * w + x];
            if (v > m) m = v;
          }
        }
        grid[by * gw + bx] = m.toDouble();
      }
    }
    // 3x3 평균을 두 번 적용해 블록 경계를 부드럽게
    for (var pass = 0; pass < 2; pass++) {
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

    // 가로 보간 인덱스는 한 번만 계산
    final ix0 = List<int>.filled(w, 0), ix1 = List<int>.filled(w, 0);
    final fxs = List<double>.filled(w, 0);
    for (var x = 0; x < w; x++) {
      final gx = (x + 0.5) / _block - 0.5;
      final a = gx.floor();
      ix0[x] = a < 0 ? 0 : (a >= gw ? gw - 1 : a);
      ix1[x] = (a + 1) < 0 ? 0 : ((a + 1) >= gw ? gw - 1 : a + 1);
      fxs[x] = gx - a;
    }

    final out = Uint8List(w * h);
    const span = _levelHigh - _levelLow;
    for (var y = 0; y < h; y++) {
      final gy = (y + 0.5) / _block - 0.5;
      final a = gy.floor();
      final iy0 = a < 0 ? 0 : (a >= gh ? gh - 1 : a);
      final iy1 = (a + 1) < 0 ? 0 : ((a + 1) >= gh ? gh - 1 : a + 1);
      final fy = gy - a;
      for (var x = 0; x < w; x++) {
        final fx = fxs[x];
        final top = grid[iy0 * gw + ix0[x]] * (1 - fx) + grid[iy0 * gw + ix1[x]] * fx;
        final bot = grid[iy1 * gw + ix0[x]] * (1 - fx) + grid[iy1 * gw + ix1[x]] * fx;
        final bg = math.max(top * (1 - fy) + bot * fy, 60.0);
        final v = g[y * w + x] * 255.0 / bg;
        final l = (v - _levelLow) * 255.0 / span;
        out[y * w + x] = l <= 0 ? 0 : (l >= 255 ? 255 : l.round());
      }
    }
    return out;
  }
}
