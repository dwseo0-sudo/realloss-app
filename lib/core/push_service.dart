import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_client.dart';
import 'firebase_options.dart';

/// FCM 푸시. Firebase 설정(firebase_options.dart)이 비어 있으면 아무 일도 하지 않는다(앱은 정상 동작).
/// 로그인(휴대폰 인증/앱 로그인) 토큰이 생기면 기기 토큰을 서버에 등록하고, 로그아웃하면 지운다.
/// 알림 문구에는 개인정보가 들어가지 않는다(서버가 의뢰번호 등만 보낸다).
class PushService {
  PushService._();

  static bool _ready = false;
  static String? _authToken; // 서버에 등록된 로그인 토큰
  static String? _deviceToken;
  static StreamSubscription<String>? _refreshSub;

  /// 알림을 눌러 앱이 열렸을 때 호출된다(linkType: DESIGN_REQUEST 등).
  static void Function(String linkType, String linkId)? onOpen;
  static RemoteMessage? _pendingOpen;

  static bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!_supported || _ready) return;
    final options = AppFirebaseOptions.current;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      _ready = true;
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpen);
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _pendingOpen = initial;
    } catch (e) {
      debugPrint('푸시 초기화를 건너뜁니다: $e');
    }
  }

  /// 앱이 완전히 뜬 뒤(onOpen 설정 후) 한 번 호출: 알림을 눌러 앱이 시작된 경우 해당 화면으로 이동.
  static void flushPendingOpen() {
    final m = _pendingOpen;
    _pendingOpen = null;
    if (m != null) _handleOpen(m);
  }

  static void _handleOpen(RemoteMessage m) {
    final type = m.data['linkType'];
    final id = m.data['linkId'];
    if (type is String && id is String && type.isNotEmpty && id.isNotEmpty) onOpen?.call(type, id);
  }

  /// 로그인 상태가 바뀔 때 호출(token == null 이면 로그아웃). 같은 토큰이면 아무것도 하지 않는다.
  static Future<void> setAuthToken(String? token) async {
    if (!_ready || token == _authToken) return;
    final old = _authToken;
    if (old != null && _deviceToken != null) await _post('/push/unregister', old, _deviceToken!);
    _authToken = token;
    if (token == null) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      _deviceToken = await FirebaseMessaging.instance.getToken();
      if (_deviceToken != null) await _post('/push/register', token, _deviceToken!);
      _refreshSub ??= FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        _deviceToken = t;
        final auth = _authToken;
        if (auth != null) unawaited(_post('/push/register', auth, t));
      });
    } catch (e) {
      debugPrint('푸시 등록을 건너뜁니다: $e');
    }
  }

  /// 로그아웃 직전에 호출: 토큰이 아직 유효할 때 이 기기의 등록을 서버에서 지운다.
  static Future<void> unregister() async {
    final auth = _authToken;
    final device = _deviceToken;
    _authToken = null;
    if (!_ready || auth == null || device == null) return;
    await _post('/push/unregister', auth, device);
  }

  static Future<void> _post(String path, String authToken, String deviceToken) async {
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/design$path'),
            headers: {'Content-Type': 'application/json; charset=utf-8', 'Authorization': 'Bearer $authToken'},
            body: jsonEncode({
              'token': deviceToken,
              'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID',
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // 푸시 등록 실패는 앱 사용에 영향을 주지 않는다. 다음 로그인/토큰 갱신 때 다시 시도한다.
    }
  }
}
