import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import '../models/app_content.dart';

/// 서버의 앱 문구/목록을 불러온다. 마지막으로 성공한 응답은 기기에 저장해 오프라인에서도 쓴다.
class AppContentRepository {
  static const _cacheKey = 'app_content_v1';

  Future<AppContent?> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return null;
      return AppContent.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<AppContent?> fetch() async {
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/api/app-content'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final text = utf8.decode(res.bodyBytes);
      final content = AppContent.fromJson(jsonDecode(text) as Map<String, dynamic>);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, text);
      return content;
    } catch (_) {
      return null; // 실패해도 기본/캐시 문구로 계속 동작한다.
    }
  }
}
