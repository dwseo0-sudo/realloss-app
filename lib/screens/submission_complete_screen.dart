import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../core/platform_features.dart';
import '../state/account_provider.dart';
import 'account/account_gate_screen.dart';
import 'account/my_page_screen.dart';
import '../state/app_content_provider.dart';
import 'claim_detail_screen.dart';
import 'claim_history_screen.dart';
import 'design/design_entry_screen.dart';

/// 제출된 청구 한 건(보험사별). 여러 보험사에 한 번에 청구하면 보험사마다 하나씩 생긴다.
class ClaimResultItem {
  final String claimId;
  final String insurerName;
  const ClaimResultItem({required this.claimId, required this.insurerName});
}

/// 청구서 제출 직후 보여주는 완료 화면. (예전에는 AlertDialog였다)
/// 뒤로가기/홈으로 = 홈 화면, "청구 상태 보기" = 해당 청구의 상세(팩스 상태) 화면.
class SubmissionCompleteScreen extends ConsumerWidget {
  final String claimId;
  final String insurerName;
  /// 제출된 보험사별 청구(1건이면 기존 화면 그대로). 비어 있으면 claimId 한 건으로 본다.
  final List<ClaimResultItem> claims;
  /// 복제/제출에 실패한 보험사(있으면 안내)
  final List<String> failedInsurers;
  final String claimTypeLabel;
  final String? causeLabel;
  final int documentCount;

  const SubmissionCompleteScreen({
    super.key,
    required this.claimId,
    required this.insurerName,
    this.claims = const [],
    this.failedInsurers = const [],
    required this.claimTypeLabel,
    required this.documentCount,
    this.causeLabel,
  });

  void _goHome(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(appContentProvider);
    final typeText =
        causeLabel == null ? claimTypeLabel : '$claimTypeLabel · $causeLabel';

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
                children: [
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(
                        color: AppColors.successSoft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_rounded,
                            color: Colors.white, size: 34),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    c.t('done.title'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    c.t('done.body'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 15, height: 1.6, color: AppColors.muted),
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        _row('보험사',
                            claims.length > 1 ? claims.map((c) => c.insurerName).join(', ') : insurerName),
                        const Divider(color: AppColors.border),
                        _row('청구종류', typeText),
                        const Divider(color: AppColors.border),
                        _row('첨부 서류', '$documentCount장'),
                      ],
                    ),
                  ),
                  if (claims.length > 1) ...[
                    const SizedBox(height: 20),
                    const Text('보험사별 청구 결과',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    const Text('보험사마다 청구서가 따로 전송됩니다. 눌러서 각 보험사의 전송 결과를 확인하세요.',
                        style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted)),
                    const SizedBox(height: 8),
                    for (final item in claims)
                      Card(
                        margin: const EdgeInsets.only(top: 8),
                        elevation: 0,
                        color: AppColors.background,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          title: Text(item.insurerName,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          trailing: const Text('결과 보기 ›',
                              style: TextStyle(color: AppColors.muted)),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => ClaimDetailScreen(claimId: item.claimId))),
                        ),
                      ),
                  ],
                  if (failedInsurers.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('${failedInsurers.join(', ')} 청구는 접수하지 못했습니다. 홈에서 해당 보험사로 다시 청구해 주세요.',
                        style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.danger)),
                  ],
                  // 모바일: 포인트 적립 안내(오픈 이벤트 기간에는 미리 적립하도록 안내)
                  if (PlatformFeatures.isMobile) ...[
                    const SizedBox(height: 24),
                    const _PointsPromoCard(),
                  ],
                  // 청구 직후 자연스럽게 보험설계 의뢰로 이어지도록 안내
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.brandSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.t('done.design.title'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(
                          c.t('done.design.body'),
                          style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.inkSub),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => const DesignEntryScreen())),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          child: Text(c.t('done.design.button')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => claims.length > 1
                            ? const ClaimHistoryScreen()
                            : ClaimDetailScreen(claimId: claimId),
                      ),
                    ),
                    child: Text(claims.length > 1 ? '청구 내역 보기' : '청구 상태 보기'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => _goHome(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.fill,
                      foregroundColor: AppColors.inkSub,
                      minimumSize: const Size.fromHeight(52),
                      textStyle: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('홈으로'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 14, color: AppColors.muted)),
          const Spacer(),
          Text(value,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// 청구 완료 화면의 포인트 안내 카드(모바일 전용).
/// - 포인트 차감이 꺼져 있을 때(오픈 이벤트): 지금은 무료이고 앞으로 포인트가 필요해질 수 있다고 알리고 미리 적립을 권한다.
/// - 차감이 켜져 있을 때: 남은 포인트를 보여 주고 적립을 권한다.
class _PointsPromoCard extends ConsumerWidget {
  const _PointsPromoCard();

  Future<void> _go(BuildContext context, WidgetRef ref) async {
    final nav = Navigator.of(context);
    if (!ref.read(accountProvider).loggedIn) {
      final ok = await nav.push<bool>(
          MaterialPageRoute(builder: (_) => const AccountGateScreen(popOnDone: true)));
      if (ok != true) return;
    }
    await nav.push(MaterialPageRoute(builder: (_) => const MyPageScreen()));
    ref.read(accountProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accountProvider);
    final c = ref.watch(appContentProvider);
    String fill(String t) =>
        t.replaceAll('{price}', '${a.pagePrice}').replaceAll('{balance}', '${a.balance}');
    final String title;
    final String body;
    if (a.loggedIn && a.chargeEnabled) {
      title = fill(c.t('done.points.charge.title'));
      body = fill(c.t('done.points.charge.body'));
    } else {
      title = fill(c.t('done.points.free.title'));
      body = fill(c.t(a.loggedIn ? 'done.points.free.body.in' : 'done.points.free.body'));
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.brandSelectedBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.brandDisabled),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.stars_rounded, color: AppColors.brand, size: 20),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.inkSub)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _go(context, ref),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(c.t(a.loggedIn ? 'done.points.button.in' : 'done.points.button.out')),
          ),
        ],
      ),
    );
  }
}
