import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/app_session.dart';
import '../../state/account_provider.dart';
import '../../state/app_content_provider.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../../widgets/design_widgets.dart';
import 'design_phone_verify_screen.dart';
import 'design_request_form_screen.dart';
import 'design_request_list_screen.dart';

/// 보험설계의뢰 시작 화면: 새 의뢰하기 / 내 의뢰 보기. 앱에 로그인돼 있으면 바로, 아니면 휴대폰 인증 후 진행한다.
class DesignEntryScreen extends ConsumerStatefulWidget {
  const DesignEntryScreen({super.key});

  @override
  ConsumerState<DesignEntryScreen> createState() => _DesignEntryScreenState();
}

class _DesignEntryScreenState extends ConsumerState<DesignEntryScreen> {
  late final DesignSessionNotifier _session;

  @override
  void initState() {
    super.initState();
    // 설계의뢰 화면을 벗어나면(뒤로가기/홈) 휴대폰 인증 정보를 지운다. 다음 의뢰 때는 다시 인증한다.
    // 화면이 닫히는 도중에 상태를 바꾸면 안 되므로 한 박자 늦춰 지운다.
    _session = ref.read(designSessionProvider.notifier);
    // 이 화면에 새로 들어올 때도 이전 인증이 남아 있으면 지운다.
    Future.microtask(_session.clear);
  }

  @override
  void dispose() {
    Future.microtask(_session.clear);
    super.dispose();
  }

  Future<bool> _ensureVerified(BuildContext context, WidgetRef ref) async {
    // 앱에 로그인돼 있으면(휴대폰 번호 인증이든 카카오/네이버 로그인이든) 그 계정의 휴대폰 번호를 쓴다.
    // 이미 인증된 세션이 있어도 계정의 번호와 다르면(예: 다른 번호로 인증했다가 나중에 로그인한 경우) 계정 번호로 바꾼다.
    // 문자 인증 없이 로그인 토큰으로 진행한다. (먼저 로그인이 아직 유효한지 서버에 확인한다. 만료됐으면 로그아웃 처리되어 아래 문자 인증으로 간다.)
    final accountNotifier = ref.read(accountProvider.notifier);
    if (ref.read(accountProvider).loggedIn) await accountNotifier.refresh();
    final acc = ref.read(accountProvider);
    final phone = acc.savedPhone;
    final token = AppSession.token;
    if (acc.loggedIn && token != null && phone != null && phone.length >= 10) {
      final cur = ref.read(designSessionProvider);
      if (!(cur.verified && cur.viaAccount && cur.phone == phone && cur.token == token)) {
        ref.read(designSessionProvider.notifier).set(token, phone, null, viaAccount: true);
      }
      return true;
    }
    // 로그인하지 않았다면, 이 화면에서 이미 문자 인증한 세션을 그대로 쓴다.
    if (ref.read(designSessionProvider).verified) return true;
    if (!context.mounted) return false;
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const DesignPhoneVerifyScreen()));
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(designSessionProvider); // 인증 상태가 바뀌면 종모양을 다시 그린다.
    // 이 화면이 열려 있는 동안 로그인/로그아웃으로 계정이 바뀌면, 이전 번호로 만든 인증 세션을 지운다(다음 진입 때 새 번호로 다시 만든다).
    ref.listen<String?>(accountProvider.select((a) => a.loggedIn ? a.savedPhone : null), (prev, next) {
      if (prev != next) Future.microtask(_session.clear);
    });
    final c = ref.watch(appContentProvider);
    final steps = c.list('design.steps');
    return Scaffold(
      appBar: AppBar(title: const Text('보험설계의뢰'), actions: appBarAccountActions()),
      body: CenteredBody(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ScreenHeading(c.t('design.entry.heading'),
                subtitle: c.t('design.entry.subtitle')),
            const SizedBox(height: 20),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _Step(i + 1, steps[i].title, steps[i].description),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () async {
                if (!await _ensureVerified(context, ref) || !context.mounted) return;
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const DesignRequestFormScreen()));
              },
              child: const Text('새 의뢰하기'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () async {
                if (!await _ensureVerified(context, ref) || !context.mounted) return;
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const DesignRequestListScreen()));
              },
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('내 의뢰 보기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final String desc;
  const _Step(this.n, this.title, this.desc);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration:
              const BoxDecoration(color: AppColors.brand, shape: BoxShape.circle),
          child: Text('$n',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(desc,
                  style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
        ),
      ],
    );
  }
}
