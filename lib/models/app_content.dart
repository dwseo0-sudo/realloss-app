import '../core/app_content_defaults.dart';

class AppListItem {
  final String title;
  final String description;
  const AppListItem(this.title, this.description);
}

/// 서버에서 받은 앱 문구/목록. 서버 값이 없으면(연결 실패, 키 없음) 앱에 넣어 둔 기본값을 쓴다.
class AppContent {
  final Map<String, String> _texts;
  final Map<String, List<AppListItem>> _lists;

  const AppContent._(this._texts, this._lists);

  static final AppContent defaults = AppContent._(const {}, const {});

  factory AppContent.fromJson(Map<String, dynamic> json) {
    final texts = <String, String>{};
    (json['texts'] as Map? ?? {}).forEach((k, v) {
      if (v is String && v.isNotEmpty) texts['$k'] = v;
    });
    final lists = <String, List<AppListItem>>{};
    (json['lists'] as Map? ?? {}).forEach((k, v) {
      final items = <AppListItem>[];
      for (final e in (v as List)) {
        final m = e as Map;
        items.add(AppListItem('${m['title'] ?? ''}', '${m['description'] ?? ''}'));
      }
      if (items.isNotEmpty) lists['$k'] = items;
    });
    return AppContent._(texts, lists);
  }

  /// 문구. 서버 값 -> 기본값 -> 빈 문자열 순.
  String t(String key) => _texts[key] ?? kDefaultTexts[key] ?? '';

  /// 목록. 서버 값 -> 기본값 -> 빈 목록 순.
  List<AppListItem> list(String key) {
    final fromServer = _lists[key];
    if (fromServer != null) return fromServer;
    final d = kDefaultLists[key] ?? const [];
    return [for (final row in d) AppListItem(row[0], row.length > 1 ? row[1] : '')];
  }
}
