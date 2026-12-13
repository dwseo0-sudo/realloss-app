import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../core/platform_features.dart';
import '../core/push_service.dart';
import '../screens/account/account_gate_screen.dart';
import '../screens/account/my_page_screen.dart';
import '../state/account_provider.dart';
import '../screens/design/design_notifications_screen.dart';
import '../state/design_session.dart';
import 'app_widgets.dart';

/// 보험설계의뢰 의뢰 상태 -> (표시 문구, 배지 색)
(String, BadgeTone) designStatusInfo(String status) => switch (status) {
      'OPEN' => ('제안 접수중', BadgeTone.brand),
      'CLOSED' => ('제안 선택 대기', BadgeTone.warning),
      'SELECTED' => ('설계사 연결 완료', BadgeTone.success),
      'CANCELED' => ('취소됨', BadgeTone.neutral),
      'EXPIRED' => ('기간 만료', BadgeTone.neutral),
      _ => (status, BadgeTone.neutral),
    };

/// 앱바 우측 종모양 아이콘 + 미읽음 숫자. 앱에 로그인했거나(또는 휴대폰 인증을 마쳤으면) 항상 보이고 30초마다 갱신한다.
class DesignBell extends ConsumerStatefulWidget {
  const DesignBell({super.key});

  @override
  ConsumerState<DesignBell> createState() => _DesignBellState();
}

class _DesignBellState extends ConsumerState<DesignBell> {
  int _unread = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  Future<void> _refresh() async {
    final token = designApiToken(ref);
    if (token == null) {
      if (mounted && _unread != 0) setState(() => _unread = 0);
      return;
    }
    try {
      final n = await ref.read(designRepositoryProvider).unreadCount(token);
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      // 알림 갱신 실패가 화면을 막으면 안 된다.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 인증 상태가 바뀌면(방금 인증했거나 만료로 해제됐거나) 숫자를 바로 다시 불러온다.
    ref.listen(designSessionProvider, (_, __) => _refresh());
    // 앱 로그인/로그아웃이 바뀌어도 바로 다시 불러온다.
    ref.listen(accountProvider.select((a) => a.loggedIn), (_, __) => _refresh());
    final verified = ref.watch(designSessionProvider).verified;
    final loggedIn = ref.watch(accountProvider).loggedIn;
    if (!verified && !loggedIn) return const SizedBox.shrink();
    return IconButton(
      tooltip: '알림',
      onPressed: () async {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => const DesignNotificationsScreen()));
        _refresh();
      },
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        backgroundColor: AppColors.danger,
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

/// 앱바 우측 계정 메뉴: 인증한 번호(마스킹) 표시 + 로그아웃. 인증 전에는 보이지 않는다.
class DesignAccountMenu extends ConsumerWidget {
  const DesignAccountMenu({super.key});

  static String _mask(String? digits) {
    final d = digits ?? '';
    if (d.length < 8) return d;
    return '${d.substring(0, 3)}-****-${d.substring(d.length - 4)}';
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('로그아웃할까요?'),
        content: const Text('로그아웃하면 이 기기에서 인증이 해제돼요. 의뢰 내역을 다시 보려면 휴대폰 인증이 필요해요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              child: const Text('로그아웃')),
        ],
      ),
    );
    if (ok != true) return;
    final token = ref.read(designSessionProvider).token;
    await PushService.unregister();
    if (token != null) await ref.read(designRepositoryProvider).logout(token);
    ref.read(designSessionProvider.notifier).clear();
    if (context.mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('로그아웃했어요')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(designSessionProvider);
    if (!session.verified) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: '계정',
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (v) {
        if (v == 'logout') _logout(context, ref);
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Text('${session.viaAccount ? '로그인한 번호' : '인증된 번호'}  ${_mask(session.phone)}',
              style: const TextStyle(fontSize: 13)),
        ),
        // 앱 로그인으로 들어온 경우 이 토큰은 앱 로그인 토큰이라 여기서 로그아웃(서버 폐기)하지 않는다(로그아웃은 내 정보 화면).
        if (!session.viaAccount) const PopupMenuItem<String>(value: 'logout', child: Text('로그아웃')),
      ],
    );
  }
}

/// 모바일 앱 앱바 우측의 사람 모양 아이콘. 로그인했으면 마이페이지, 아니면 로그인 화면으로 이동한다.
class MyPageButton extends ConsumerWidget {
  const MyPageButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(accountProvider).loggedIn;
    return IconButton(
      tooltip: loggedIn ? '마이페이지' : '로그인',
      onPressed: () async {
        if (loggedIn) {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPageScreen()));
        } else {
          await Navigator.push(
              context, MaterialPageRoute(builder: (_) => const AccountGateScreen(popOnDone: true)));
        }
        ref.read(accountProvider.notifier).refresh();
      },
      icon: Icon(loggedIn ? Icons.person_rounded : Icons.person_outline_rounded,
          color: loggedIn ? AppColors.brand : AppColors.inkSub, size: 26),
    );
  }
}

/// 홈과 보험설계의뢰 화면이 함께 쓰는 앱바 우측 아이콘.
/// 모바일: 알림 종 + 마이페이지(사람 모양). Windows: 알림 종(휴대폰 인증 후) + 인증 계정 메뉴.
List<Widget> appBarAccountActions() => PlatformFeatures.isMobile
    ? const [DesignBell(), MyPageButton()]
    : const [DesignBell(), DesignAccountMenu()];
