import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../models/consent_term.dart';

/// 서버가 돌려준 업무 오류(예: 인증번호 불일치, 마감). [message]는 사용자에게 그대로 보여줘도 된다.
class DesignApiException implements Exception {
  final int status;
  final String message;
  DesignApiException(this.status, this.message);

  bool get isUnauthorized => status == 401;

  @override
  String toString() => message;
}

/// 보험설계의뢰 API. 로그인 대신 휴대폰 인증으로 받은 token을 Authorization 헤더로 보낸다.
class DesignRepository {
  static const _timeout = Duration(seconds: 15);

  Future<dynamic> _send(String method, String path,
      {Map<String, dynamic>? body, String? token}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/design$path');
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null) 'Authorization': 'Bearer $token',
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

  // 휴대폰 인증
  Future<Map<String, dynamic>> requestOtp(String phone) async =>
      Map<String, dynamic>.from(
          await _send('POST', '/otp/request', body: {'phone': phone}));

  Future<Map<String, dynamic>> verifyOtp(String phone, String code) async =>
      Map<String, dynamic>.from(await _send('POST', '/otp/verify',
          body: {'phone': phone, 'code': code}));

  // 공개 정보
  Future<Map<String, dynamic>> options() async =>
      Map<String, dynamic>.from(await _send('GET', '/options'));

  Future<List<Map<String, dynamic>>> searchFc(String q) async {
    final list =
        await _send('GET', '/fcs?q=${Uri.encodeQueryComponent(q)}') as List;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<ConsentTerm>> fetchTerms({String scope = 'DESIGN'}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/consent-terms?scope=$scope');
    final res = await http.get(uri).timeout(_timeout);
    if (res.statusCode != 200) {
      throw DesignApiException(res.statusCode, '약관을 불러오지 못했습니다.');
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list
        .map((e) => ConsentTerm.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // 의뢰
  Future<Map<String, dynamic>> create(
          String token, Map<String, dynamic> body) async =>
      Map<String, dynamic>.from(
          await _send('POST', '/requests', body: body, token: token));

  Future<List<Map<String, dynamic>>> myRequests(String token) async {
    final list = await _send('GET', '/requests', token: token) as List;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> detail(String token, String id) async =>
      Map<String, dynamic>.from(await _send('GET', '/requests/$id', token: token));

  Future<Map<String, dynamic>> select(
          String token, String id, int proposalId) async =>
      Map<String, dynamic>.from(await _send('POST', '/requests/$id/select',
          body: {'proposalId': proposalId}, token: token));

  Future<Map<String, dynamic>> agreeKb(String token, String id) async =>
      Map<String, dynamic>.from(
          await _send('POST', '/requests/$id/kb-consent', token: token));

  Future<void> cancel(String token, String id) async {
    await _send('POST', '/requests/$id/cancel', token: token);
  }

  /// 서버의 세션 토큰을 폐기한다(실패해도 앱은 로컬 세션을 지운다).
  Future<void> logout(String token) async {
    try {
      await _send('POST', '/logout', token: token);
    } catch (_) {}
  }

  // 알림
  Future<Map<String, dynamic>> notifications(String token) async =>
      Map<String, dynamic>.from(
          await _send('GET', '/notifications', token: token));

  Future<int> unreadCount(String token) async {
    final r = await _send('GET', '/notifications/unread-count', token: token);
    return (r['unreadCount'] as num).toInt();
  }

  Future<void> markRead(String token, int id) async {
    await _send('POST', '/notifications/$id/read', token: token);
  }

  Future<void> markAllRead(String token) async {
    await _send('POST', '/notifications/read-all', token: token);
  }
}
