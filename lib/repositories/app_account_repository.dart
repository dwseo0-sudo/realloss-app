import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../core/app_session.dart';
import 'design_repository.dart' show DesignApiException;

/// 모바일 앱 계정/포인트 API(/api/app). 오류는 [DesignApiException]으로 던져 화면이 메시지를 그대로 보여 준다.
class AppAccountRepository {
  static const _timeout = Duration(seconds: 15);

  Future<dynamic> _send(String method, String path,
      {Map<String, dynamic>? body, String? token}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/app$path');
    final t = token == null ? AppSession.token : (token.isEmpty ? null : token);
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (t != null) 'Authorization': 'Bearer $t',
    };
    http.Response res;
    try {
      res = method == 'GET'
          ? await http.get(uri, headers: headers).timeout(_timeout)
          : await http
              .post(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
    } catch (_) {
      throw DesignApiException(0, '서버에 연결할 수 없습니다. 네트워크를 확인해주세요.');
    }
    final text = utf8.decode(res.bodyBytes);
    final dynamic json = text.isEmpty ? null : jsonDecode(text);
    if (res.statusCode >= 400) {
      final msg = (json is Map && json['message'] is String)
          ? json['message'] as String
          : '요청을 처리하지 못했습니다 (${res.statusCode})';
      throw DesignApiException(res.statusCode, msg);
    }
    return json;
  }

  /// 휴대폰 OTP 인증 토큰으로 가입한다.
  Future<Map<String, dynamic>> register(
          {required String otpToken, required String phone, required String pin}) async =>
      Map<String, dynamic>.from(await _send('POST', '/account/register',
          token: otpToken, body: {'phone': phone, 'pin': pin}));

  Future<Map<String, dynamic>> login(String phone, String pin) async =>
      Map<String, dynamic>.from(await _send('POST', '/account/login',
          token: '', body: {'phone': phone, 'pin': pin}));

  /// 카카오/네이버 로그인([provider]: 'kakao' / 'naver', 제공자가 인증한 휴대폰 번호 사용). 가입된 번호면 로그인 결과(+token),
  /// 처음이면 {needPin:true, phone, token(휴대폰 인증 토큰)}. 전화번호 동의가 없으면 DesignApiException(status 412).
  /// [resetPin] 이 true 면 '간편인증번호를 잊었어요'용: 로그인하지 않고 {needPin:true, phone, token(본인 확인 토큰)}만 받는다.
  /// [verifyOnly] 가 true 면 보험설계의뢰용: 로그인/가입 없이 {needPin:true, phone, token(휴대폰 인증 토큰)}만 받는다.
  Future<Map<String, dynamic>> socialLogin(String provider, String accessToken, {bool resetPin = false, bool verifyOnly = false}) async =>
      Map<String, dynamic>.from(await _send('POST', '/account/$provider/login',
          token: '', body: {'accessToken': accessToken, if (resetPin) 'resetPin': true, if (verifyOnly) 'verifyOnly': true}));

  /// 네이버 로그인(서버 방식) 시작: 브라우저로 열 네이버 로그인 주소를 받는다.
  Future<String> naverStart(String codeChallenge, {bool reprompt = false}) async {
    final r = Map<String, dynamic>.from(await _send('POST', '/oauth/naver/start',
        token: '', body: {'codeChallenge': codeChallenge, 'reprompt': reprompt}));
    return r['authUrl'] as String;
  }

  /// 로그인을 마치고 돌아온 ticket 으로 로그인 결과를 받는다(카카오 로그인과 같은 응답 형태).
  Future<Map<String, dynamic>> naverRedeem(String ticket, String codeVerifier, {bool resetPin = false, bool verifyOnly = false}) async =>
      Map<String, dynamic>.from(await _send('POST', '/oauth/naver/redeem',
          token: '', body: {'ticket': ticket, 'codeVerifier': codeVerifier, if (resetPin) 'resetPin': true, if (verifyOnly) 'verifyOnly': true}));

  Future<void> resetPin(
          {required String otpToken, required String phone, required String pin}) async =>
      _send('POST', '/account/pin/reset',
          token: otpToken, body: {'phone': phone, 'pin': pin});

  /// 로그인 전에도 읽는 공개 설정: {loginRequired, chargeEnabled, pagePrice}
  /// iOS 앱은 platform=IOS 를 보내 포털의 'iOS 소셜 로그인 표시' 설정을 따른다.
  Future<Map<String, dynamic>> publicSettings() async => Map<String, dynamic>.from(
      await _send('GET', !kIsWeb && Platform.isIOS ? '/settings?platform=IOS' : '/settings', token: ''));

  /// 회원 탈퇴(앱 로그인 토큰 + 간편인증번호). 포인트·광고 기록과 계정이 삭제된다.
  Future<void> withdraw(String pin) async =>
      _send('POST', '/account/withdraw', body: {'pin': pin});

  /// 서버가 플랫폼별 광고 단위를 구분하므로 광고 관련 호출에는 내 플랫폼(ANDROID / IOS)을 같이 보낸다.
  static String get _adPlatform => !kIsWeb && Platform.isIOS ? 'IOS' : 'ANDROID';

  Future<Map<String, dynamic>> me() async =>
      Map<String, dynamic>.from(await _send('GET', '/me?platform=$_adPlatform'));

  Future<List<Map<String, dynamic>>> history() async {
    final list = await _send('GET', '/points/history?limit=100') as List;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// 광고를 보기 전에 서버에 세션을 만든다. {sessionId, userId}
  Future<Map<String, dynamic>> createAdSession() async =>
      Map<String, dynamic>.from(await _send('POST', '/ads/session?platform=$_adPlatform'));

  /// 광고 보상(서버 측 검증)이 도착했는지 확인한다. {status, granted, balance, ...}
  Future<Map<String, dynamic>> adSessionStatus(String sessionId) async =>
      Map<String, dynamic>.from(await _send('GET', '/ads/session/$sessionId?platform=$_adPlatform'));
}
