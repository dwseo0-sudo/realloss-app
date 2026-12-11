import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/claim_detail.dart';
import '../state/claim_submission_provider.dart';

/// claimId별 상세 조회 (청구확인 화면에서 사용)
final claimDetailProvider =
    FutureProvider.family<ClaimDetail, String>((ref, claimId) async {
  final repository = ref.read(claimRepositoryProvider);
  return repository.fetchClaimDetail(claimId);
});
