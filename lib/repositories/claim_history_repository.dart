import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/claim_summary.dart';

/// 이 기기에서 제출한 청구 이력을 SharedPreferences에 저장/조회한다.
/// 서버에 로그인/사용자 개념이 없어서, "청구확인" 목록은 기기 로컬 저장을 기준으로 한다.
/// (앱을 지우거나 기기를 바꾸면 이력이 사라진다는 한계가 있다.)
class ClaimHistoryRepository {
  static const _storageKey = 'claim_history_v1';

  Future<void> add(ClaimSummary summary) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await _readAll(prefs);
    list.insert(0, summary); // 최신 항목이 위로 오도록
    await prefs.setString(
      _storageKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<ClaimSummary>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    return _readAll(prefs);
  }

  Future<List<ClaimSummary>> _readAll(SharedPreferences prefs) async {
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> data = jsonDecode(raw);
      return data
          .map((e) => ClaimSummary.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
