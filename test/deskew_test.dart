import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:realloss_claim_app/core/deskew.dart';

/// 글자 줄처럼 보이는 가로 막대를 [deg]도 기울여 그린 흰 바탕 이미지.
img.Image _lines(double deg) {
  final im = img.Image(width: 900, height: 1200, numChannels: 3);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  final t = math.tan(deg * math.pi / 180);
  for (var row = 0; row < 20; row++) {
    final y0 = 150 + row * 45;
    for (var x = 80; x < 820; x++) {
      if ((x ~/ 14) % 5 == 4) continue; // 글자 사이 간격
      final y = (y0 + (x - 450) * t).round();
      for (var k = 0; k < 8; k++) {
        im.setPixelRgb(x, y + k, 20, 20, 20);
      }
    }
  }
  return im;
}

void main() {
  test('기울어진 줄의 각도를 찾는다', () {
    expect(Deskewer.estimateAngle(_lines(3)), closeTo(3, 0.6));
    expect(Deskewer.estimateAngle(_lines(-2)), closeTo(-2, 0.6));
  });

  test('똑바른 이미지는 건드리지 않는다', () {
    expect(Deskewer.deskewBytes(img.encodeJpg(_lines(0))), isNull);
  });

  test('기울어진 이미지를 보정해 다시 저장한다', () {
    final out = Deskewer.deskewBytes(img.encodeJpg(_lines(4)));
    expect(out, isNotNull);
    final fixed = img.decodeImage(out!)!;
    expect(Deskewer.estimateAngle(fixed).abs(), lessThan(0.8));
  });
}
