import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// 한 면의 "잉크" 측정값(진단 로그/판정용).
class BlankStats {
  /// 검사 영역 전체에서 진한 점(밝기 < 160)의 비율
  final double dark;

  /// 검사 영역 전체에서 종이 색(중앙값)보다 뚜렷하게 어두운 점(옅은 인쇄 포함)의 비율
  final double faint;

  /// 검사 영역을 격자로 나눴을 때 한 칸 안의 진한 점 비율 최대값(위/아래 가장자리에만 조금 있는 문서를 잡는다)
  final double cellDark;

  /// 한 칸 안의 옅은 인쇄 비율 최대값
  final double cellFaint;
  const BlankStats(this.dark, this.faint, this.cellDark, this.cellFaint);

  bool get isBlank =>
      dark < BlankPageDetector.inkRatio &&
      faint < BlankPageDetector.faintRatio &&
      cellDark < BlankPageDetector.cellInkRatio &&
      cellFaint < BlankPageDetector.cellFaintRatio;

  String _pct(double v) => '${(v * 100).toStringAsFixed(3)}%';

  @override
  String toString() => 'dark=${_pct(dark)} faint=${_pct(faint)} cellDark=${_pct(cellDark)} cellFaint=${_pct(cellFaint)}';
}

/// 양면 스캔에서 인쇄되지 않은 뒷면(거의 흰 면)을 가려낸다.
///
/// 서류를 잘못 지우는 것(누락)이 빈 면이 남는 것보다 훨씬 나쁘므로 보수적으로 판단한다.
///  - 검사 영역: 좌우 8%(스캐너 그림자·펀치 구멍)와 위아래 3%(그림자)만 빼고 거의 전체를 본다.
///    머리말/표/꼬리말/직인/쪽번호처럼 페이지 맨 위·아래에만 내용이 있는 서류도 서류로 잡기 위해서다.
///  - 전체 비율(dark/faint)뿐 아니라, 격자 한 칸 안에 글자가 몰려 있는지(cellDark/cellFaint)도 본다.
///    페이지 전체로는 적어도 한곳에 글자가 모여 있으면 서류다.
///  - 진한 글자(<160)뿐 아니라 종이 색보다 35 이상 어두운 옅은 인쇄도 서류로 본다.
class BlankPageDetector {
  BlankPageDetector._();

  static const int _analysisLongSide = 500;
  static const int _darkLevel = 160; // 0~255, 이보다 어두우면 '잉크'로 본다
  static const int _faintDelta = 35; // 종이 색(중앙값)보다 이만큼 이상 어두우면 '옅은 인쇄'로 본다
  static const double _marginX = 0.08; // 좌우 제외 비율
  static const double _marginY = 0.03; // 위아래 제외 비율
  static const int _gridCols = 10, _gridRows = 14;

  static const double inkRatio = 0.0015; // 영역 전체의 0.15% 미만이면 (진한 글자 기준) 빈 면
  static const double faintRatio = 0.0030; // 영역 전체의 0.30% 미만이면 (옅은 인쇄 기준) 빈 면
  static const double cellInkRatio = 0.04; // 한 칸의 4% 이상이 진하면 글자가 있는 것
  static const double cellFaintRatio = 0.08; // 한 칸의 8% 이상이 옅은 인쇄면 글자가 있는 것

  /// 별도 isolate 에서 실행한다(큰 이미지를 읽어도 화면이 멈추지 않도록).
  static Future<bool> isBlank(String path) async => (await stats(path))?.isBlank ?? false;

  /// 측정값. 읽지 못하면 null(= 지우지 않는다).
  static Future<BlankStats?> stats(String path) => compute(_statsEntry, path);

  static BlankStats? _statsEntry(String path) {
    try {
      return statsBytes(File(path).readAsBytesSync());
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static bool isBlankBytes(Uint8List bytes) => statsBytes(bytes)?.isBlank ?? false;

  @visibleForTesting
  static BlankStats? statsBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final small = img.copyResize(
      decoded,
      width: decoded.width >= decoded.height ? _analysisLongSide : null,
      height: decoded.width >= decoded.height ? null : _analysisLongSide,
    );
    final gray = img.grayscale(small);
    final x0 = (gray.width * _marginX).round(), x1 = (gray.width * (1 - _marginX)).round();
    final y0 = (gray.height * _marginY).round(), y1 = (gray.height * (1 - _marginY)).round();
    final w = x1 - x0, h = y1 - y0;
    if (w <= 0 || h <= 0) return null;

    // 검사 영역의 밝기 분포(히스토그램)로 종이 색(중앙값)을 구한다.
    final hist = List<int>.filled(256, 0);
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        hist[gray.getPixel(x, y).r.toInt().clamp(0, 255)]++;
      }
    }
    final total = w * h;
    var acc = 0, median = 255;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc * 2 >= total) {
        median = v;
        break;
      }
    }
    final faintLevel = median - _faintDelta;

    // 전체 + 격자 칸별 집계
    final cellDarkN = List<int>.filled(_gridCols * _gridRows, 0);
    final cellFaintN = List<int>.filled(_gridCols * _gridRows, 0);
    final cellTotal = List<int>.filled(_gridCols * _gridRows, 0);
    var dark = 0, faint = 0;
    for (var y = y0; y < y1; y++) {
      final gy = ((y - y0) * _gridRows ~/ h).clamp(0, _gridRows - 1);
      for (var x = x0; x < x1; x++) {
        final gx = ((x - x0) * _gridCols ~/ w).clamp(0, _gridCols - 1);
        final c = gy * _gridCols + gx;
        final v = gray.getPixel(x, y).r.toInt();
        cellTotal[c]++;
        if (v < _darkLevel) {
          dark++;
          cellDarkN[c]++;
        }
        if (v < faintLevel) {
          faint++;
          cellFaintN[c]++;
        }
      }
    }
    var cellDark = 0.0, cellFaint = 0.0;
    for (var c = 0; c < cellTotal.length; c++) {
      if (cellTotal[c] == 0) continue;
      final d = cellDarkN[c] / cellTotal[c], f = cellFaintN[c] / cellTotal[c];
      if (d > cellDark) cellDark = d;
      if (f > cellFaint) cellFaint = f;
    }
    return BlankStats(dark / total, faint / total, cellDark, cellFaint);
  }

  /// [paths] 중 빈 면 파일을 지우고, 남은 파일 경로를 돌려준다. 전부 빈 면이면 지우지 않는다.
  /// [log] 가 있으면 면마다 측정값과 판정을 한 줄씩 남긴다(누락 원인 확인용).
  static Future<List<String>> removeBlank(List<String> paths, {void Function(String line)? log}) async {
    final keep = <String>[];
    final blank = <String>[];
    for (final p in paths) {
      final s = await stats(p);
      final isBlankPage = s?.isBlank ?? false;
      log?.call('${p.split(RegExp(r'[\\/]')).last} ${s ?? 'unreadable'} -> ${isBlankPage ? 'BLANK(삭제)' : 'keep'}');
      (isBlankPage ? blank : keep).add(p);
    }
    if (keep.isEmpty) return paths; // 판단이 이상하면 전부 남긴다
    for (final p in blank) {
      try {
        File(p).deleteSync();
      } catch (_) {}
    }
    return keep;
  }
}
