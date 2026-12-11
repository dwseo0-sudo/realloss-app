import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ad_service.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart' show DesignApiException;
import '../../state/account_provider.dart';
import '../../widgets/centered_body.dart';
import 'account_gate_screen.dart';
import 'withdraw_screen.dart';
import 'point_history_screen.dart';

/// 마이페이지(모바일 앱): 내 포인트, 적립/이용 내역, 포인트 적립 방법, 광고 보고 포인트 적립.
class MyPageScreen extends ConsumerStatefulWidget {
  /// true 이면 열자마자 '광고 보고 포인트 적립' 카드로 이동한다.
  final bool scrollToAd;
  const MyPageScreen({super.key, this.scrollToAd = false});

  @override
  ConsumerState<MyPageScreen> createState() => _MyPageScreenState();
}

class _MyPageScreenState extends ConsumerState<MyPageScreen> {
  final _adKey = GlobalKey();
  bool _highlightAd = false;
  bool _watching = false;
  String? _adMessage;

  @override
  void initState() {
    super.initState();
    ref.read(accountProvider.notifier).refresh();
    if (widget.scrollToAd) WidgetsBinding.instance.addPostFrameCallback((_) => _goToAd());
  }

  void _goToAd() {
    final ctx = _adKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 450), curve: Curves.easeOut, alignment: 0.1);
    setState(() => _highlightAd = true);
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _highlightAd = false);
    });
  }

  Future<void> _watchAd() async {
    if (_watching) return;
    setState(() {
      _watching = true;
      _adMessage = null;
    });
    try {
      final r = await ref.read(accountProvider.notifier).watchAd();
      if (!mounted) return;
      setState(() {
        if (r.granted > 0) {
          _adMessage = '${r.granted}P 가 적립되었어요.';
        } else if (!r.watched) {
          _adMessage = '광고를 끝까지 시청해야 포인트가 적립돼요.';
        } else {
          _adMessage = '시청을 확인하는 중이에요. 확인되면 자동으로 적립돼요.';
        }
      });
      ref.read(accountProvider.notifier).refresh();
    } on DesignApiException catch (e) {
      if (mounted) setState(() => _adMessage = e.message);
    } finally {
      if (mounted) setState(() => _watching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('마이페이지')),
      body: CenteredBody(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (!a.loggedIn) _loginPrompt() else ...[
              _summary(a),
              const SizedBox(height: 16),
              _historyTile('적립 내역', Icons.add_circle_outline, PointHistoryMode.earn),
              _historyTile('이용 내역', Icons.receipt_long_outlined, PointHistoryMode.use),
              const SizedBox(height: 24),
              _earnMethods(a),
              const SizedBox(height: 24),
              _adCard(a),
              const SizedBox(height: 28),
              Center(
                child: TextButton(
                  onPressed: () {
                    ref.read(accountProvider.notifier).logout();
                    Navigator.pop(context);
                  },
                  child: const Text('로그아웃', style: TextStyle(color: AppColors.muted)),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () async {
                    final done = await Navigator.push<bool>(
                        context, MaterialPageRoute(builder: (_) => const WithdrawScreen()));
                    if (done == true && context.mounted) Navigator.pop(context);
                  },
                  child: const Text('회원 탈퇴', style: TextStyle(color: AppColors.hint, fontSize: 13)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _loginPrompt() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('로그인하면 포인트를 확인할 수 있어요',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const AccountGateScreen(popOnDone: true)));
                ref.read(accountProvider.notifier).refresh();
              },
              child: const Text('로그인 / 회원가입'),
            ),
          ],
        ),
      );

  Widget _summary(AccountState a) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('내 포인트', style: TextStyle(color: Color(0xFFDCE5FF), fontSize: 13)),
            const SizedBox(height: 4),
            Text('${a.balance}P',
                style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(
              a.chargeEnabled
                  ? '청구서류 1장당 ${a.pagePrice}P가 사용돼요'
                  : '지금은 포인트 없이도 청구할 수 있어요',
              style: const TextStyle(color: Color(0xFFDCE5FF), fontSize: 13),
            ),
          ],
        ),
      );

  Widget _historyTile(String title, IconData icon, PointHistoryMode mode) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: AppColors.brand),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => PointHistoryScreen(mode: mode))),
      );

  Widget _earnMethods(AccountState a) {
    final adLine = a.adEnabled
        ? '광고 보기  ${a.adMin}~${a.adMax}P (하루 최대 ${a.adDailyLimit}회)'
        : '광고 보기 (준비 중)';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('포인트 적립 방법',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
        const SizedBox(height: 8),
        _methodRow(Icons.person_add_alt_1_outlined, '회원가입', '+${a.signupPoints}P (1회)'),
        _methodRow(Icons.today_outlined, '하루 1번 로그인', '+${a.dailyPoints}P'),
        _methodRow(Icons.ondemand_video_outlined, adLine.split('  ').first, adLine.contains('  ') ? adLine.split('  ').last : '',
            onTap: _goToAd),
      ],
    );
  }

  Widget _methodRow(IconData icon, String title, String value, {VoidCallback? onTap}) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: AppColors.brand),
        title: Text(title),
        subtitle: value.isEmpty ? null : Text(value),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: onTap,
      );

  Widget _adCard(AccountState a) {
    final canWatch = AdService.available && a.adAvailable && a.adRemaining > 0 && !_watching;
    final String hint;
    if (!a.adAvailable || !AdService.available) {
      hint = '광고 보상은 준비 중이에요.';
    } else if (a.adRemaining <= 0) {
      hint = '오늘 광고 보상은 모두 받았어요. 내일 다시 이용해 주세요.';
    } else {
      hint = '오늘 ${a.adRemaining}회 더 받을 수 있어요.';
    }
    return AnimatedContainer(
      key: _adKey,
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _highlightAd ? const Color(0xFFD9E4FF) : AppColors.brandSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _highlightAd ? AppColors.brand : Colors.transparent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('광고 보고 포인트 적립',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
          const SizedBox(height: 8),
          Text(
            '광고를 끝까지 시청하면 ${a.adMin}~${a.adMax}P가 적립돼요. 광고를 중간에 닫으면 적립되지 않아요. '
            '광고를 누를 필요는 없어요.',
            style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.inkSub),
          ),
          const SizedBox(height: 6),
          Text(hint, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          if (_adMessage != null) ...[
            const SizedBox(height: 8),
            Text(_adMessage!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brandSoftText)),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: canWatch ? _watchAd : null,
            child: _watching
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('광고 보고 포인트 받기'),
          ),
        ],
      ),
    );
  }
}
