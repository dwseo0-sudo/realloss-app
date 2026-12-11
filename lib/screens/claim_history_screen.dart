import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import '../state/claim_history_provider.dart';
import '../widgets/app_widgets.dart';
import '../widgets/insurer_logo.dart';
import 'claim_detail_screen.dart';

/// 청구확인: 이 기기에서 제출한 청구 이력 목록 (로컬 저장 기준).
/// 팩스 전송 상태는 서버에만 있으므로 목록에서는 보여주지 않고, 상세 화면에서 조회한다.
class ClaimHistoryScreen extends ConsumerWidget {
  const ClaimHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(claimHistoryProvider);
    final dateFormat = DateFormat('yyyy.MM.dd HH:mm');

    return StepScaffold(
      title: '청구 확인',
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(claimHistoryProvider),
        child: historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => ListView(
            children: [
              ErrorRetry(
                message: '이력을 불러오지 못했습니다',
                onRetry: () => ref.invalidate(claimHistoryProvider),
              ),
            ],
          ),
          data: (history) {
            if (history.isEmpty) {
              return ListView(
                children: const [
                  EmptyState(
                    icon: Icons.inbox_outlined,
                    message: '아직 제출한 청구 건이 없습니다',
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: history.length + 1,
              separatorBuilder: (_, index) =>
                  SizedBox(height: index == 0 ? 14 : 10),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Expanded(child: ScreenHeading('내 청구 내역')),
                      Text('이 기기에서 제출한 ${history.length}건',
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted)),
                    ],
                  );
                }
                final item = history[index - 1];
                return AppCard(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ClaimDetailScreen(claimId: item.claimId),
                    ),
                  ),
                  child: Row(
                    children: [
                      InsurerInitialAvatar(name: item.insurerName, size: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.insurerName} · ${item.claimTypeLabel}',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text('${dateFormat.format(item.submittedAt)} 제출',
                                style: const TextStyle(
                                    fontSize: 13, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          color: AppColors.iconMuted),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
