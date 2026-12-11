import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/app_content.dart';
import '../repositories/app_content_repository.dart';

/// 앱 문구 상태. 처음엔 기본 문구, 이어서 기기 캐시, 서버 응답 순으로 바뀐다.
class AppContentNotifier extends StateNotifier<AppContent> {
  AppContentNotifier() : super(AppContent.defaults) {
    refresh();
  }

  final _repo = AppContentRepository();

  Future<void> refresh() async {
    final cached = await _repo.loadCached();
    if (cached != null && mounted) state = cached;
    final fresh = await _repo.fetch();
    if (fresh != null && mounted) state = fresh;
  }
}

final appContentProvider =
    StateNotifierProvider<AppContentNotifier, AppContent>((ref) => AppContentNotifier());
