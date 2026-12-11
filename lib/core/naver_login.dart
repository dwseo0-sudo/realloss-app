import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import '../repositories/app_account_repository.dart';
import '../repositories/design_repository.dart' show DesignApiException;
import 'kakao_login.dart' show SocialCanceled;
import 'platform_features.dart';

/// 휴대전화번호 제공에 동의하지 않아 다시 동의를 받아야 할 때.
class NaverConsentNeeded implements Exception {
  const NaverConsentNeeded();
}

/// 네이버 로그인(모바일 전용, 서버 방식). Client ID/Secret 은 서버에만 있고 앱에는 없다.
/// 앱은 서버에서 받은 주소를 브라우저로 열고, 로그인을 마치면 서버가 halonaclaim://naver?ticket=... 로 돌려보낸다.
/// ticket 은 앱이 만든 codeVerifier 를 가진 앱만 쓸 수 있다(다른 앱이 가로채도 소용없다).
class NaverLogin {
  NaverLogin._();

  static const callbackScheme = 'halonaclaim';

  static bool get available => PlatformFeatures.isMobile;

  static String _base64Url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  /// 브라우저 로그인을 진행하고 (ticket, codeVerifier)를 돌려준다. 사용자가 닫으면 [SocialCanceled],
  /// 전화번호 동의가 없으면 [NaverConsentNeeded], 그 밖의 실패는 [DesignApiException].
  static Future<({String ticket, String verifier})> authenticate(AppAccountRepository repo, {bool reprompt = false}) async {
    final rnd = Random.secure();
    final verifier = _base64Url(List<int>.generate(32, (_) => rnd.nextInt(256))); // 43자
    final challenge = _base64Url(sha256.convert(utf8.encode(verifier)).bytes);
    final authUrl = await repo.naverStart(challenge, reprompt: reprompt);
    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(url: authUrl, callbackUrlScheme: callbackScheme);
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') throw const SocialCanceled();
      rethrow;
    }
    final q = Uri.parse(result).queryParameters;
    final ticket = q['ticket'];
    if (ticket != null && ticket.isNotEmpty) return (ticket: ticket, verifier: verifier);
    switch (q['error']) {
      case 'phone_consent':
        throw const NaverConsentNeeded();
      case 'denied':
        throw DesignApiException(0, '네이버 로그인을 취소했거나 동의하지 않으셨어요.');
      case 'expired':
        throw DesignApiException(0, '시간이 지나 로그인이 만료됐어요. 다시 시도해 주세요.');
      default:
        throw DesignApiException(0, '네이버 로그인을 진행하지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
  }
}
