import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/claim_summary.dart';
import '../repositories/claim_history_repository.dart';

final claimHistoryRepositoryProvider =
    Provider((ref) => ClaimHistoryRepository());

/// 청구확인 화면의 목록. ref.invalidate(claimHistoryProvider)로 새로고침한다.
final claimHistoryProvider = FutureProvider<List<ClaimSummary>>((ref) async {
  final repository = ref.read(claimHistoryRepositoryProvider);
  return repository.getAll();
});
