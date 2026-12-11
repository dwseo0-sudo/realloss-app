import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

/// API 서버 기본 설정.
/// 배포 후에는 --dart-define=API_BASE_URL=https://<서버주소> 로 덮어써서 사용하세요.
class ApiConfig {
  ApiConfig._();

  static const String productionUrl = 'https://api.halona.kr';
  static const String _override = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;

    // 릴리스 빌드(스토어 배포 포함)는 --dart-define 을 빠뜨려도 운영 서버(HTTPS)로 연결한다.
    if (kReleaseMode) return productionUrl;

    // Android 에뮬레이터에서는 호스트 PC의 localhost가 에뮬레이터 자신을 가리키므로
    // 10.0.2.2(에뮬레이터가 호스트 루프백을 가리키도록 예약된 특수 주소)를 써야 한다.
    // 실기기 테스트 시에는 --dart-define=API_BASE_URL=http://<PC의 실제 IP>:8775 로 재정의할 것.
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8775';
    }
    return 'http://localhost:8775';
  }
}
