import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// 사진 촬영/갤러리 선택 직후, 정식 OCR 없이 오프라인으로 실행하는
/// 가벼운 이미지 품질 검사 결과. 흐림(초점)/밝기/해상도만 확인해서
/// 재촬영이 필요한지 판단하는 용도이며, 문서 내용을 읽거나 이해하지는 않는다.
class ImageQualityResult {
  final bool isGood;
  final List<String> issues;
  final double blurScore;
  final double brightness;
  final int width;
  final int height;

  const ImageQualityResult({
    required this.isGood,
    required this.issues,
    required this.blurScore,
    required this.brightness,
    required this.width,
    required this.height,
  });
}

class ImageQualityChecker {
  // 아래 임계값들은 실제 촬영 데이터로 계속 튜닝이 필요한 경험적 기준값이다.
  static const double _blurVarianceThreshold = 80; // 낮을수록 흐린 사진
  static const double _darkThreshold = 55; // 0~255 기준, 이보다 어두우면 경고
  static const double _brightThreshold = 220; // 이보다 밝으면(빛 반사/과다노출) 경고
  static const int _minShortSide = 600; // px, 이보다 작으면 해상도 부족
  static const int _analysisLongSide = 900; // 분석용 축소 기준 (원본 파일은 그대로 첨부됨)

  /// UI 스레드를 막지 않도록 별도 isolate(compute)에서 분석을 실행한다.
  /// [scanned]=true(스캐너/파일 가져오기)면 흰 종이 스캔본이 '너무 밝음'으로 오판되지 않도록
  /// 밝기/초점 검사는 건너뛰고 해상도만 확인한다.
  ///
  /// 검사가 끝나지 않거나(큰 사진 + 디버그 실행 등) 예외가 나도 화면이 멈추지 않도록 시간 제한을 두고,
  /// 그 경우에는 첨부를 막지 않고 통과시킨다.
  static Future<ImageQualityResult> check(String filePath,
      {bool scanned = false}) async {
    try {
      if (scanned) {
        // 스캔본/가져온 파일은 해상도만 보면 되므로 이미지를 디코딩하지 않고 크기만 읽는다(즉시 끝남).
        return await _sizeOnly(filePath).timeout(const Duration(seconds: 15));
      }
      return await compute(_analyzeEntry, [filePath, scanned])
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      return const ImageQualityResult(
        isGood: true,
        issues: [],
        blurScore: 0,
        brightness: 0,
        width: 0,
        height: 0,
      );
    }
  }

  /// 이미지를 디코딩하지 않고 헤더에서 가로/세로만 읽어 해상도를 확인한다(엔진 네이티브).
  static Future<ImageQualityResult> _sizeOnly(String filePath) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      final bytes = await File(filePath).readAsBytes();
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      final shortSide = w < h ? w : h;
      final issues = <String>[
        if (shortSide < _minShortSide) '해상도가 낮습니다 ($w x $h)',
      ];
      return ImageQualityResult(
        isGood: issues.isEmpty,
        issues: issues,
        blurScore: 0,
        brightness: 0,
        width: w,
        height: h,
      );
    } on FileSystemException {
      return const ImageQualityResult(
        isGood: false,
        issues: ['이미지 파일을 읽을 수 없습니다'],
        blurScore: 0,
        brightness: 0,
        width: 0,
        height: 0,
      );
    } catch (_) {
      return const ImageQualityResult(
        isGood: false,
        issues: ['이미지를 인식할 수 없습니다'],
        blurScore: 0,
        brightness: 0,
        width: 0,
        height: 0,
      );
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  static ImageQualityResult _analyzeEntry(List<Object> args) =>
      _analyze(args[0] as String, scanned: args[1] as bool);

  static ImageQualityResult _analyze(String filePath, {bool scanned = false}) {
    final Uint8List bytes;
    try {
      bytes = File(filePath).readAsBytesSync();
    } catch (_) {
      return const ImageQualityResult(
        isGood: false,
        issues: ['이미지 파일을 읽을 수 없습니다'],
        blurScore: 0,
        brightness: 0,
        width: 0,
        height: 0,
      );
    }

    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const ImageQualityResult(
        isGood: false,
        issues: ['이미지를 인식할 수 없습니다'],
        blurScore: 0,
        brightness: 0,
        width: 0,
        height: 0,
      );
    }

    final width = decoded.width;
    final height = decoded.height;

    // 분석 비용을 줄이기 위한 축소본. 실제로 서버에 첨부되는 원본 파일에는 영향 없음.
    final longSide = width > height ? width : height;
    final analysisImage = longSide > _analysisLongSide
        ? img.copyResize(
            decoded,
            width: width >= height ? _analysisLongSide : null,
            height: width >= height ? null : _analysisLongSide,
          )
        : decoded;
    final gray = img.grayscale(analysisImage);

    final brightness = _averageBrightness(gray);
    final blurScore = _laplacianVariance(gray);

    final issues = <String>[];
    final shortSide = width < height ? width : height;
    if (shortSide < _minShortSide) {
      issues.add('해상도가 낮습니다 ($width x $height)');
    }
    if (!scanned) {
      if (blurScore < _blurVarianceThreshold) {
        issues.add('사진 초점이 흐립니다');
      }
      if (brightness < _darkThreshold) {
        issues.add('사진이 너무 어둡습니다');
      } else if (brightness > _brightThreshold) {
        issues.add('빛 반사로 사진이 너무 밝습니다');
      }
    }

    return ImageQualityResult(
      isGood: issues.isEmpty,
      issues: issues,
      blurScore: blurScore,
      brightness: brightness,
      width: width,
      height: height,
    );
  }

  static double _averageBrightness(img.Image gray) {
    double sum = 0;
    final total = gray.width * gray.height;
    if (total == 0) return 0;
    for (final pixel in gray) {
      sum += pixel.r.toDouble(); // 그레이스케일이므로 r=g=b
    }
    return sum / total;
  }

  /// 3x3 라플라시안 커널 응답의 분산을 구한다.
  /// 값이 작을수록(고주파 성분이 적을수록) 흐릿한 사진일 가능성이 높다.
  static double _laplacianVariance(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    if (w < 3 || h < 3) return 0;

    double sum = 0;
    double sumSq = 0;
    int count = 0;

    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        final center = gray.getPixel(x, y).r.toDouble();
        final up = gray.getPixel(x, y - 1).r.toDouble();
        final down = gray.getPixel(x, y + 1).r.toDouble();
        final left = gray.getPixel(x - 1, y).r.toDouble();
        final right = gray.getPixel(x + 1, y).r.toDouble();
        final response = (up + down + left + right) - (4 * center);
        sum += response;
        sumSq += response * response;
        count++;
      }
    }

    if (count == 0) return 0;
    final mean = sum / count;
    return (sumSq / count) - (mean * mean);
  }
}
