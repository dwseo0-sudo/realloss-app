import 'package:flutter/services.dart' show PlatformException;
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'platform_features.dart';

/// 사용자가 소셜(카카오/네이버) 로그인 창을 닫은 경우.
class SocialCanceled implements Exception {
  const SocialCanceled();
}

/// 카카오 로그인(모바일 전용). 앱은 액세스 토큰만 받아 서버에 보내고, 서버가 카카오에 확인한다.
class KakaoLogin {
  KakaoLogin._();

  /// 카카오 디벨로퍼스 > 앱 > 앱 키 > 네이티브 앱 키(앱에 포함되는 공개 키). AndroidManifest 의 scheme(kakao<키>)와 같아야 한다.
  static const nativeAppKey = 'aa5026d7c566cd72394c81b5011b3931';

  static bool get available => PlatformFeatures.isMobile;

  static void init() {
    if (!available) return;
    KakaoSdk.init(nativeAppKey: nativeAppKey);
  }

  /// 사용자가 로그인 창을 닫은 경우인지(플랫폼 오류 CANCELED 또는 카카오 SDK 의 cancelled).
  static bool _isCancel(Object e) =>
      (e is PlatformException && e.code == 'CANCELED') || (e is KakaoClientException && e.reason == ClientErrorCause.cancelled);

  /// 전화번호 동의가 아직 없을 때 추가 동의를 받고 새 액세스 토큰을 돌려준다.
  static Future<String> requestPhoneConsent() async {
    try {
      final token = await UserApi.instance.loginWithNewScopes(['phone_number']);
      return token.accessToken;
    } catch (e) {
      if (_isCancel(e)) throw const SocialCanceled();
      rethrow;
    }
  }

  /// 카카오톡이 설치돼 있으면 카카오톡으로, 아니면(또는 카카오톡 로그인이 안 되면) 카카오계정(브라우저)으로 로그인해 액세스 토큰을 돌려준다.
  static Future<String> login() async {
    try {
      OAuthToken token;
      if (await isKakaoTalkInstalled()) {
        try {
          token = await UserApi.instance.loginWithKakaoTalk();
        } catch (e) {
          if (_isCancel(e)) throw const SocialCanceled();
          token = await UserApi.instance.loginWithKakaoAccount();
        }
      } else {
        token = await UserApi.instance.loginWithKakaoAccount();
      }
      return token.accessToken;
    } catch (e) {
      if (_isCancel(e)) throw const SocialCanceled();
      rethrow;
    }
  }

  /// 오류 원인을 알아보기 위한 짧은 설명(오류 내용 + 이 기기 앱의 키 해시). 카카오 콘솔에 등록할 키 해시와 비교할 때 쓴다.
  static Future<String> describeError(Object e) async {
    var origin = '';
    try {
      origin = await KakaoSdk.origin;
    } catch (_) {}
    final msg = e.toString().replaceAll('\n', ' ');
    return '${msg.length > 160 ? msg.substring(0, 160) : msg}${origin.isNotEmpty ? ' / 키 해시: $origin' : ''}';
  }
}
