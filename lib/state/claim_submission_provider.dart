import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repositories/claim_repository.dart';

final claimRepositoryProvider = Provider((ref) => ClaimRepository());

/// 제출 진행 상태 (로딩/에러/성공한 claimId)
final claimSubmissionProvider =
    StateProvider<AsyncValue<String>?>((ref) => null);
