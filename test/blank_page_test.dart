import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:realloss_claim_app/core/blank_page.dart';

Uint8List _png(void Function(img.Image) draw) {
  final im = img.Image(width: 400, height: 560);
  img.fill(im, color: img.ColorRgb8(250, 250, 250));
  draw(im);
  return Uint8List.fromList(img.encodePng(im));
}

void main() {
  test('아무것도 없는 면은 빈 면', () {
    expect(BlankPageDetector.isBlankBytes(_png((_) {})), isTrue);
  });

  test('가장자리 그림자만 있어도 빈 면', () {
    final bytes = _png((im) => img.fillRect(im, x1: 0, y1: 0, x2: 12, y2: 560, color: img.ColorRgb8(20, 20, 20)));
    expect(BlankPageDetector.isBlankBytes(bytes), isTrue);
  });

  test('옅은 인쇄(흐린 글자)만 있는 면도 서류로 본다', () {
    // 진한 점(<160)은 없지만 종이(250)보다 뚜렷이 어두운(200) 줄이 있는 면
    final bytes = _png((im) {
      for (var i = 0; i < 12; i++) {
        img.fillRect(im, x1: 60, y1: 80 + i * 30, x2: 340, y2: 86 + i * 30, color: img.ColorRgb8(200, 200, 200));
      }
    });
    final s = BlankPageDetector.statsBytes(bytes)!;
    expect(s.dark, lessThan(BlankPageDetector.inkRatio));
    expect(s.isBlank, isFalse);
  });

  test('맨 위 표와 맨 아래 꼬리말(직인/쪽번호)만 있는 면도 서류', () {
    final bytes = _png((im) {
      // 위쪽 표 두 줄(4.5~6%), 아래쪽 꼬리말(93%)
      for (var i = 0; i < 2; i++) {
        img.fillRect(im, x1: 70, y1: 25 + i * 14, x2: 330, y2: 31 + i * 14, color: img.ColorRgb8(40, 40, 40));
      }
      img.fillRect(im, x1: 70, y1: 520, x2: 130, y2: 528, color: img.ColorRgb8(40, 40, 40));
      img.fillRect(im, x1: 170, y1: 520, x2: 230, y2: 528, color: img.ColorRgb8(40, 40, 40));
      img.fillRect(im, x1: 270, y1: 520, x2: 340, y2: 528, color: img.ColorRgb8(40, 40, 40));
    });
    expect(BlankPageDetector.isBlankBytes(bytes), isFalse);
  });

  test('펀치 구멍(왼쪽 가장자리 어두운 원)만 있는 면은 빈 면', () {
    final bytes = _png((im) {
      img.fillCircle(im, x: 24, y: 140, radius: 9, color: img.ColorRgb8(30, 30, 30));
      img.fillCircle(im, x: 24, y: 420, radius: 9, color: img.ColorRgb8(30, 30, 30));
    });
    expect(BlankPageDetector.isBlankBytes(bytes), isTrue);
  });

  test('종이 색 잡음 정도의 얼룩은 빈 면', () {
    final bytes = _png((im) => img.fillRect(im, x1: 100, y1: 100, x2: 300, y2: 400, color: img.ColorRgb8(238, 238, 238)));
    expect(BlankPageDetector.isBlankBytes(bytes), isTrue);
  });

  test('글자/선이 있는 면은 빈 면이 아님', () {
    final bytes = _png((im) {
      for (var i = 0; i < 12; i++) {
        img.fillRect(im, x1: 60, y1: 80 + i * 30, x2: 340, y2: 86 + i * 30, color: img.ColorRgb8(30, 30, 30));
      }
    });
    expect(BlankPageDetector.isBlankBytes(bytes), isFalse);
  });
}
