import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../../widgets/design_widgets.dart';
import 'design_request_detail_screen.dart';

/// 내 의뢰 목록 (휴대폰 인증으로 조회).
class DesignRequestListScreen extends ConsumerStatefulWidget {
  const DesignRequestListScreen({super.key});

  @override
  ConsumerState<DesignRequestListScreen> createState() =>
      _DesignRequestListScreenState();
}

class _DesignRequestListScreenState
    extends ConsumerState<DesignRequestListScreen> {
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final token = designApiToken(ref);
    if (token == null) throw DesignApiException(401, '휴대폰 인증이 필요합니다.');
    try {
      return await ref.read(designRepositoryProvider).myRequests(token);
    } on DesignApiException catch (e) {
      if (e.isUnauthorized) ref.read(designSessionProvider.notifier).clear();
      rethrow;
    }
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('내 보험설계 의뢰'), actions: appBarAccountActions()),
      body: CenteredBody(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ErrorRetry(message: '${snap.error}', onRetry: _reload);
            }
            final items = snap.data!;
            if (items.isEmpty) {
              return const Center(
                  child: Text('접수한 의뢰가 없어요',
                      style: TextStyle(color: AppColors.muted)));
            }
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final r = items[i];
                  final (label, tone) = designStatusInfo('${r['status']}');
                  return AppCard(
                    onTap: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => DesignRequestDetailScreen(
                                  requestId: '${r['requestId']}')));
                      _reload();
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('의뢰 ${r['requestNo']}',
                                  style: const TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(
                                  '${r['createdAt']} 접수 · 제안서 ${r['proposalCount']}/${r['maxProposals']}',
                                  style: const TextStyle(
                                      fontSize: 13, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        StatusBadge(label: label, tone: tone),
                        const Icon(Icons.chevron_right_rounded,
                            color: AppColors.iconMuted),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
