import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../core/platform_features.dart';
import 'account/claim_login_gate.dart';
import '../state/app_content_provider.dart';
import '../widgets/brand_logo.dart';
import '../widgets/centered_body.dart';
import '../widgets/design_widgets.dart' show appBarAccountActions;
import 'claim_history_screen.dart';
import 'design/design_entry_screen.dart';
import 'insurer_selection_screen.dart';

/// 앱 시작 화면. 보험금 청구 시작과 기존 청구 확인, 두 갈래로 안내한다.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(appContentProvider);
    return Scaffold(
      body: SafeArea(
        // 넓은 화면(태블릿/데스크톱)에서는 가운데 정렬 + 최대 폭 제한
        child: CenteredBody(
          maxWidth: 640,
          child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BrandLogo(height: 34),
                  ),
                ),
                // 모바일: 알림 종(로그인하면 항상 표시, 안 읽은 수 표시) + 마이페이지(사람 모양). 보험설계의뢰 화면과 같은 아이콘이다.
                if (PlatformFeatures.isMobile) ...appBarAccountActions(),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              c.t('home.title'),
              style: const TextStyle(
                fontSize: 27,
                height: 1.35,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              c.t('home.subtitle'),
              style: const TextStyle(
                  fontSize: 15, height: 1.55, color: AppColors.muted),
            ),
            const SizedBox(height: 28),
            _StartClaimCard(
              badge: c.t('home.claim.badge'),
              title: c.t('home.claim.title'),
              subtitle: c.t('home.claim.subtitle'),
              onTap: () async {
                // 서버의 '로그인 필수' 설정이 켜져 있으면 청구를 시작하기 전에 로그인부터 안내한다.
                if (!await ensureLoginForClaim(context, ref)) return;
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const InsurerSelectionScreen()),
                );
              },
            ),
            const SizedBox(height: 12),
            _DesignRequestCard(
              title: c.t('home.design.title'),
              subtitle: c.t('home.design.subtitle'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DesignEntryScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _HistoryCard(
              title: c.t('home.history.title'),
              subtitle: c.t('home.history.subtitle'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ClaimHistoryScreen()),
              ),
            ),
            const SizedBox(height: 28),
            _ChecklistCard(
              title: c.t('home.checklist.title'),
              items: [for (final i in c.list('home.checklist')) i.title],
            ),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.shield_outlined,
                      size: 14, color: AppColors.muted),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    c.t('home.footer'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.muted, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
            ),
        ),
      ),
    );
  }
}

class _StartClaimCard extends StatelessWidget {
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _StartClaimCard({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: AppColors.brand,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.add_rounded,
                          color: Colors.white, size: 28),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(badge,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                          const SizedBox(height: 4),
                          Text(subtitle,
                              style: const TextStyle(
                                  fontSize: 14, color: Color(0xFFDCE5FF))),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HistoryCard(
      {required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.brandSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.fact_check_outlined,
                    color: AppColors.brand, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.iconMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChecklistCard extends StatelessWidget {
  final String title;
  final List<String> items;
  const _ChecklistCard({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 6,
            children: [
              for (final item in items)
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(item,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, color: AppColors.inkSub)),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 보험금 청구와 같은 레벨의 메뉴: 보험설계사에게 설계/보장분석 제안을 받는다.
class _DesignRequestCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _DesignRequestCard(
      {required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.brand, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.brandSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.shield_moon_outlined,
                    color: AppColors.brand, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: AppColors.brand),
            ],
          ),
        ),
      ),
    );
  }
}
