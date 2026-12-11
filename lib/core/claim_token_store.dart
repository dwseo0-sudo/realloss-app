import 'package:shared_preferences/shared_preferences.dart';

/// 청구별 접근 토큰(X-Claim-Token)을 이 기기에 보관한다.
/// 서버가 청구 생성 때 한 번만 내려주는 값이라 잃어버리면 그 청구는 이 앱에서 열 수 없다.
class ClaimTokenStore {
  static const _prefix = 'claim_token_';
  static const headerName = 'X-Claim-Token';
  static final Map<String, String> _cache = {};

  static Future<void> save(String claimId, String token) async {
    _cache[claimId] = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$claimId', token);
  }

  static Future<String?> get(String claimId) async {
    final cached = _cache[claimId];
    if (cached != null) return cached;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('$_prefix$claimId');
    if (token != null) _cache[claimId] = token;
    return token;
  }

  /// 이미 한 번 불러온 토큰을 동기로 쓴다(Image.network 헤더용). 없으면 빈 맵.
  static Map<String, String> cachedHeaders(String claimId) {
    final t = _cache[claimId];
    return t == null ? const {} : {headerName: t};
  }

  /// 요청 헤더. 토큰이 없으면 헤더 없이 보내 서버가 401로 거절하게 한다.
  static Future<Map<String, String>> headers(String claimId,
      {Map<String, String> extra = const {}}) async {
    final t = await get(claimId);
    return {...extra, if (t != null) headerName: t};
  }
}
