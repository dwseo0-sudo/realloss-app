import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/consent_term.dart';
import '../repositories/consent_repository.dart';

final consentRepositoryProvider = Provider((ref) => ConsentRepository());

final consentTermsProvider = FutureProvider<List<ConsentTerm>>((ref) async {
  final repository = ref.read(consentRepositoryProvider);
  return repository.fetchTerms();
});
