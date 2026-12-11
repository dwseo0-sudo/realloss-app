import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// 실행 환경(모바일/Windows)에 따라 달라지는 기능을 한 곳에서 판단한다.
/// - 모바일(Android/iOS): 카메라 촬영 + 갤러리, 주소 검색(WebView)
/// - Windows: 스캐너/파일 가져오기, 주소 직접 입력(WebView 미지원)
class PlatformFeatures {
  PlatformFeatures._();

  static bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static bool get isWindows => !kIsWeb && Platform.isWindows;

  /// 카메라 촬영 가능 여부 (모바일만)
  static bool get canUseCamera => isMobile;

  /// 다음 우편번호 주소 검색 가능 여부. 모바일은 WebView, 웹은 팝업 창으로 지원하고
  /// Windows 데스크톱은 WebView 미지원이라 직접 입력한다.
  static bool get canSearchAddress => isMobile || kIsWeb;

  /// 스캐너/파일 가져오기 방식의 서류 입력 (Windows 등 데스크톱)
  static bool get useScannerImport => !isMobile;

  /// 보험설계의뢰에서 고객이 FC를 직접 조회·지정할 수 있는지 (Windows/데스크톱).
  /// 모바일은 항상 여러 보험설계사에게 의뢰한다.
  static bool get canPickFc => !isMobile;
}
