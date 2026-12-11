import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../state/account_provider.dart';
import '../../widgets/centered_body.dart';

const _kindLabel = {
  'SIGNUP': '가입 보너스',
  'DAILY': '출석(로그인) 적립',
  'AD': '광고 시청',
  'CLAIM_USE': '청구서류 전송',
  'REFUND': '전송 실패 환불',
  'ADJUST': '포인트 조정',
};

final _historyProvider = FutureProvider.autoDispose((ref) async {
  return ref.read(appAccountRepositoryProvider).history();
});

enum PointHistoryMode { all, earn, use }

/// 내 포인트 적립/이용 내역. earn = 적립 내역(+), use = 이용 내역(-), all = 전체.
class PointHistoryScreen extends ConsumerWidget {
  final PointHistoryMode mode;
  const PointHistoryScreen({super.key, this.mode = PointHistoryMode.all});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acc = ref.watch(accountProvider);
    final hist = ref.watch(_historyProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (mode) {
          PointHistoryMode.earn => '적립 내역',
          PointHistoryMode.use => '이용 내역',
          PointHistoryMode.all => '포인트 내역',
        }),
      ),
      body: CenteredBody(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('보유 포인트', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 4),
            Text('${acc.balance}P',
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 20),
            hist.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('내역을 불러오지 못했어요: $e', style: const TextStyle(color: AppColors.danger)),
              data: (all) {
                final rows = all.where((r) {
                  final a = (r['amount'] as num);
                  return switch (mode) {
                    PointHistoryMode.earn => a > 0,
                    PointHistoryMode.use => a < 0,
                    PointHistoryMode.all => true,
                  };
                }).toList();
                return rows.isEmpty
                  ? const Text('아직 내역이 없어요.', style: TextStyle(color: AppColors.muted))
                  : Column(children: [
                      for (final r in rows)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_kindLabel[r['kind']] ?? '${r['kind']}'),
                          subtitle: Text('${r['createdAt']}'.substring(0, 16)),
                          trailing: Text(
                            '${(r['amount'] as num) > 0 ? '+' : ''}${r['amount']}P',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: (r['amount'] as num) > 0 ? AppColors.brand : AppColors.inkSub),
                          ),
                        ),
                    ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}
