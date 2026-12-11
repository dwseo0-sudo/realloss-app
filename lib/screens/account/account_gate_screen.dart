import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart' show DesignApiException;
import '../../state/account_provider.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/centered_body.dart';
import '../home_screen.dart';
import 'pin_input.dart';
import 'signup_screen.dart';

/// 모바일 앱 첫 화면: 간편인증번호(PIN)로 로그인하거나 회원가입한다. '나중에 할게요'로 건너뛸 수 있다.
/// [popOnDone] 이 true 이면(홈에서 열었을 때) 완료 후 이전 화면으로 돌아가고, 아니면 홈으로 이동한다.
class AccountGateScreen extends ConsumerStatefulWidget {
  final bool popOnDone;
  const AccountGateScreen({super.key, this.popOnDone = false});

  @override
  ConsumerState<AccountGateScreen> createState() => _AccountGateScreenState();
}

class _AccountGateScreenState extends ConsumerState<AccountGateScreen> {
  final _pin = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  /// 소셜 로그인 후 간편인증번호 확인이 필요해서 이 화면에 왔을 때의 안내 문구.
  String? _notice;
  /// 이 화면에서 간편인증번호를 틀린 횟수(앱 안에서만 센다)와, 서버가 잠겼다고 알린 상태.
  int _fails = 0;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    ref.read(accountProvider.notifier).loadSaved().then((_) {
      if (!mounted) return;
      // 이 기기에 인증된 번호가 없으면 로그인 화면 대신 바로 휴대폰 번호 인증(→ 간편인증번호 설정)으로 간다.
      if (ref.read(accountProvider).savedPhone == null) {
        _startVerify();
      } else {
        setState(() => _loading = false);
      }
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  /// 휴대폰 번호 인증 → 간편인증번호 설정. 번호 입력과 간편인증번호 입력이 한 화면에 같이 보이지 않는다.
  static const _socialNotice =
      '간편 로그인 확인이 끝났어요. 보안을 위해 이 계정의 간편인증번호를 한 번 입력해 주세요. 기억나지 않으면 아래 \'간편인증번호를 잊었어요\'를 눌러 주세요.';

  Future<void> _startVerify() async {
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const SignupScreen()));
    if (!mounted) return;
    if (ok == true) {
      _done();
    } else if (ref.read(accountProvider).savedPhone != null && !ref.read(accountProvider).loggedIn) {
      // 소셜 로그인 후 간편인증번호 확인이 필요한 경우: 저장된 번호의 간편인증번호 입력 화면을 보여준다.
      setState(() {
        _loading = false;
        _notice = _socialNotice;
      });
    } else if (widget.popOnDone) {
      Navigator.pop(context, false);
    } else {
      _done(); // 인증을 건너뛰면 홈으로
    }
  }

  void _done() {
    if (!mounted) return;
    if (widget.popOnDone) {
      Navigator.pop(context, true);
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    }
  }

  Future<void> _login(String phone, String pin) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final daily = await ref.read(accountProvider.notifier).login(phone, pin);
      if (!mounted) return;
      if (daily > 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('오늘의 출석 포인트 ${daily}P 가 적립되었어요.')));
      }
      _done();
    } on DesignApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          if (e.status == 429) {
            _locked = true;
          } else if (e.status == 401) {
            _fails++;
          }
        });
        _pin.clear();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPin(String? phone) async {
    await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => SignupScreen(mode: SignupMode.resetPin, initialPhone: phone)));
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(accountProvider).savedPhone;
    return Scaffold(
      body: SafeArea(
        child: CenteredBody(
          maxWidth: 480,
          child: (_loading || saved == null)
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: BrandLogo(height: 34)),
                    const SizedBox(height: 40),
                    ..._loginBody(saved),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : () => widget.popOnDone ? Navigator.pop(context, false) : _done(),
                        child: const Text('나중에 할게요', style: TextStyle(color: AppColors.muted)),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _loginBody(String saved) {
    final masked = saved.length < 8
        ? ''
        : '${saved.substring(0, 3)}-****-${saved.substring(saved.length - 4)}';
    return [
      ScreenHeading('간편인증번호를 입력해주세요', subtitle: masked.isEmpty ? null : masked),
      if (_notice != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.brandSelectedBg, borderRadius: BorderRadius.circular(10)),
          child: Text(_notice!, style: const TextStyle(fontSize: 13, color: AppColors.ink)),
        ),
      ],
      const SizedBox(height: 24),
      PinInput(
        controller: _pin,
        inline: true,
        enabled: !_busy,
        onCompleted: (pin) => _login(saved, pin),
      ),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
      ],
      // 계속 시도하다 잠기지 않도록: 2번 틀렸거나 이미 잠겼으면 재설정을 권한다.
      if (_fails >= 2 || _locked) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _locked
                    ? '시도가 많아 잠겼어요. 기다리지 않고 간편인증번호를 새로 정할 수 있어요.'
                    : '간편인증번호가 기억나지 않으면 계속 시도하지 말고 재설정해 주세요. 여러 번 틀리면 10분간 잠겨요.',
                style: const TextStyle(fontSize: 13, color: AppColors.ink),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _resetPin(saved),
                child: const Text('간편인증번호 재설정'),
              ),
            ],
          ),
        ),
      ],
      if (_busy) const Padding(padding: EdgeInsets.only(top: 14), child: Center(child: CircularProgressIndicator())),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
              onPressed: _busy ? null : () => _resetPin(saved),
              child: const Text('간편인증번호를 잊었어요')),
          TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await ref.read(accountProvider.notifier).forgetDevice();
                      if (mounted) _startVerify();
                    },
              child: const Text('다른 번호로')),
        ],
      ),
    ];
  }
}
