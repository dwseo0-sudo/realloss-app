import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Firebase 앱 설정값(공개 값이라 코드에 둬도 됩니다. 서비스 계정 키/.p8 같은 비밀값은 여기에 넣지 마세요).
/// Firebase 콘솔 > 프로젝트 설정 > 일반 > 내 앱 에서 Android/iOS 앱을 등록하면 보이는 값을 채웁니다.
/// 비어 있으면 푸시 알림은 꺼진 채로 앱이 정상 동작합니다.
class AppFirebaseOptions {
  AppFirebaseOptions._();

  static const _projectId = 'halona-realloss';
  static const _messagingSenderId = '307271652517';

  static const _androidApiKey = 'AIzaSyAZ582Nh0ffa2vg0Xu0qEk8EjJvmmDDSe8';
  static const _androidAppId = '1:307271652517:android:4cd4c321599402d7bae94c'; // 예: 1:1234567890:android:abcdef...

  static const _iosApiKey = 'AIzaSyBr-iEFoBFBVJhRZvG0zcZpv_U3eJaW0OI';
  static const _iosAppId = '1:307271652517:ios:646b53b42b0ec4f2bae94c'; // 예: 1:1234567890:ios:abcdef...

  /// 현재 플랫폼의 옵션. 설정이 비어 있거나 지원하지 않는 플랫폼이면 null.
  static FirebaseOptions? get current {
    if (kIsWeb || _projectId.isEmpty || _messagingSenderId.isEmpty) return null;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        if (_androidApiKey.isEmpty || _androidAppId.isEmpty) return null;
        return const FirebaseOptions(
          apiKey: _androidApiKey,
          appId: _androidAppId,
          messagingSenderId: _messagingSenderId,
          projectId: _projectId,
        );
      case TargetPlatform.iOS:
        if (_iosApiKey.isEmpty || _iosAppId.isEmpty) return null;
        return const FirebaseOptions(
          apiKey: _iosApiKey,
          appId: _iosAppId,
          messagingSenderId: _messagingSenderId,
          projectId: _projectId,
          iosBundleId: 'com.halona.reallossclaim',
        );
      default:
        return null;
    }
  }
}
