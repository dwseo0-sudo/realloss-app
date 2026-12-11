/// 모바일 앱 로그인 토큰(메모리). 청구 API 가 계정을 알 수 있도록 Authorization 헤더에 싣는다.
/// 앱을 닫으면 사라지며, 다시 열면 간편인증번호(PIN)로 로그인한다.
class AppSession {
  AppSession._();

  static String? token;

  static Map<String, String> get authHeader =>
      token == null ? const {} : {'Authorization': 'Bearer $token'};
}
