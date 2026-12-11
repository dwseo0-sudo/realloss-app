import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/insurer.dart';
import '../repositories/insurer_repository.dart';

final insurerRepositoryProvider = Provider((ref) => InsurerRepository());

final insurerListProvider = FutureProvider<List<Insurer>>((ref) async {
  final repository = ref.read(insurerRepositoryProvider);
  return repository.fetchInsurers();
});
