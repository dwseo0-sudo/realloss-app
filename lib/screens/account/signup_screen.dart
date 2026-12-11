import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart' show DesignApiException;
import '../../state/account_provider.dart';
import '../../state/design_session.dart' show designRepositoryProvider;
import '../../core/kakao_login.dart';
import '../../core/naver_login.dart';
import '../../widgets/social_login_buttons.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../customer_info_screen.dart' show PhoneNumberFormatter;
import 'pin_input.dart';

enum SignupMode { signup, resetPin }

/// 휴대폰 인증 -> 간편인증번호 설정(처음이면 가입, 이미 가입된 번호면 새 번호로 설정) 또는 간편인증번호 재설정. 성공하면 true 를 돌려준다.
class SignupScreen extends ConsumerStatefulWidget {
  final SignupMode mode;
  final String? initialPhone;
  /// 카카오가 인증한 번호처럼 이미 휴대폰 인증을 마친 경우의 인증 토큰. 있으면 간편인증번호 설정부터 시작한다.
  final String? verifiedToken;
  const SignupScreen({super.key, this.mode = SignupMode.signup, this.initialPhone, this.verifiedToken});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

enum _Stage { phone, otp, pin }

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  _Stage _stage = _Stage.phone;
  bool _busy = false;
  bool _agree = false;
  String? _error;
  String? _otpToken;

  bool get _isSignup => widget.mode == SignupMode.signup;
  String get _digits => _phone.text.replaceAll('-', '');

  @override
  void initState() {
    super.initState();
    // 간편 로그인(카카오/네이버)이 켜져 있는지 서버(업무포털 설정)에서 받아 온다.
    Future.microtask(() => ref.read(accountProvider.notifier).loadPublicSettings());
    final p = widget.initialPhone;
    if (p != null && p.isNotEmpty) {
      _phone.text = p.length == 11
          ? '${p.substring(0, 3)}-${p.substring(3, 7)}-${p.substring(7)}'
          : p;
    }
    if (widget.verifiedToken != null) {
      _otpToken = widget.verifiedToken;
      _stage = _Stage.pin;
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _pin.dispose();
    _pin2.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } on DesignApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestOtp() async {
    if (_digits.length < 10) {
      setState(() => _error = '휴대폰 번호를 정확히 입력해주세요.');
      return;
    }
    if (_isSignup && !_agree) {
      setState(() => _error = '개인정보 수집·이용에 동의해 주세요.');
      return;
    }
    await _run(() async {
      await ref.read(designRepositoryProvider).requestOtp(_digits);
      if (mounted) setState(() => _stage = _Stage.otp);
    });
  }

  Future<void> _verifyOtp() async {
    if (_code.text.trim().length < 6) {
      setState(() => _error = '인증번호 6자리를 입력해주세요.');
      return;
    }
    await _run(() async {
      final res = await ref.read(designRepositoryProvider).verifyOtp(_digits, _code.text.trim());
      if (mounted) {
        setState(() {
          _otpToken = res['token'] as String;
          _stage = _Stage.pin;
        });
      }
    });
  }

  Future<void> _submitPin() async {
    if (_pin.text.length != 6) {
      setState(() => _error = '간편인증번호 6자리를 입력해주세요.');
      return;
    }
    if (_pin.text != _pin2.text) {
      setState(() => _error = '두 번호가 서로 달라요. 다시 확인해주세요.');
      return;
    }
    await _run(() async {
      final notifier = ref.read(accountProvider.notifier);
      if (_isSignup) {
        try {
          final r = await notifier.register(otpToken: _otpToken!, phone: _digits, pin: _pin.text);
          if (!mounted) return;
          final total = (r['signupGranted'] ?? 0) + (r['dailyGranted'] ?? 0);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(total > 0 ? '가입 완료! ${r['signupGranted']}P 가 지급되었어요.' : '가입이 완료되었어요.')));
        } on DesignApiException catch (e) {
          // 이미 가입된 번호(다른 기기/재설치): 방금 인증했으므로 새 간편인증번호로 바꾸고 바로 로그인한다.
          if (e.status != 409) rethrow;
          await notifier.resetPin(otpToken: _otpToken!, phone: _digits, pin: _pin.text);
          await notifier.login(_digits, _pin.text);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('간편인증번호를 설정했어요.')));
        }
      } else {
        await notifier.resetPin(otpToken: _otpToken!, phone: _digits, pin: _pin.text);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('간편인증번호를 바꿨어요. 새 번호로 로그인해 주세요.')));
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  /// 켜진 간편 로그인이 하나라도 있는지(업무포털 설정 + 모바일).
  bool _socialVisible() {
    final a = ref.read(accountProvider);
    return (a.kakaoLoginEnabled && KakaoLogin.available) || (a.naverLoginEnabled && NaverLogin.available);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountProvider); // 간편 로그인 켜짐/꺼짐이 바뀌면 다시 그린다.
    return Scaffold(
      appBar: AppBar(title: Text(_isSignup ? '휴대폰 인증' : '간편인증번호 재설정')),
      // 사업자 정보(카카오 비즈 앱 심사에서 서비스 화면에 표시를 요구한다. 사업자등록증과 같아야 한다).
      // 화면 맨 아래에 고정해, 위쪽 내용(간편 로그인 버튼이 늘어나도)과 상관없이 항상 보인다. 키보드가 올라오면 숨긴다.
      bottomNavigationBar: MediaQuery.of(context).viewInsets.bottom > 0
          ? null
          : SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: FittedBox(
                      fit: BoxFit.scaleDown, // 화면이 좁으면 글자를 줄여서 한 줄을 유지한다.
                      child: const Text(
                        '상호 : 할로나IS  |  사업자등록번호 : 770-04-03894  |  고객센터 : 010-9545-2500',
                        maxLines: 1,
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      body: CenteredBody(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ScreenHeading(
              switch (_stage) {
                _Stage.phone => _isSignup ? '로그인 방법을 선택해주세요' : '휴대폰 번호를 입력해주세요',
                _Stage.otp => '인증번호를 입력해주세요',
                _Stage.pin => '간편인증번호를 정해주세요',
              },
              subtitle: switch (_stage) {
                _Stage.phone => _isSignup ? '개인정보 수집·이용에 동의한 뒤, 간편 로그인이나 휴대폰 번호 인증으로 시작해요.' : '문자로 인증번호를 보내드려요.',
                _Stage.otp => '받은 6자리 인증번호를 입력해주세요.',
                _Stage.pin => '앞으로 이 숫자 6자리로 로그인해요. 생일이나 연속된 숫자는 피해주세요.',
              },
            ),
            const SizedBox(height: 24),
            if (_stage == _Stage.phone) ...[
              // 1) 개인정보 동의(가입일 때만) - 어떤 방법으로 시작하든 먼저 동의한다.
              if (_isSignup) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _agree,
                  onChanged: (v) => setState(() => _agree = v ?? false),
                  title: const Text('개인정보 수집·이용에 동의합니다 (필수)', style: TextStyle(fontSize: 14)),
                  subtitle: GestureDetector(
                    onTap: () => launchUrl(Uri.parse('https://www.halona.kr/privacy.html'),
                        mode: LaunchMode.externalApplication),
                    child: const Text('개인정보 처리방침 보기',
                        style: TextStyle(fontSize: 12, color: AppColors.brand, decoration: TextDecoration.underline)),
                  ),
                ),
                const SizedBox(height: 16),
                // 2) 간편 로그인(카카오/네이버) - 업무포털에서 켠 방식만 보인다.
                if (_socialVisible()) ...[
                  const Text('간편 로그인', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  SocialLoginButtons(
                    showDivider: false,
                    canStart: () {
                      if (_agree) return true;
                      setState(() => _error = '개인정보 수집·이용에 동의해 주세요.');
                      return false;
                    },
                    onLoggedIn: () {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('로그인했어요.')));
                      Navigator.pop(context, true);
                    },
                    // 카카오/네이버가 인증한 번호: 문자 인증을 건너뛰고 간편인증번호 설정으로 간다.
                    onNeedPin: (phone, token) {
                      if (!mounted) return;
                      setState(() {
                        _phone.text = phone.length == 11 ? '${phone.substring(0, 3)}-${phone.substring(3, 7)}-${phone.substring(7)}' : phone;
                        _otpToken = token;
                        _stage = _Stage.pin;
                        _error = null;
                      });
                    },
                    // 마지막 간편인증번호 확인 후 오래됨: 번호는 저장돼 있으니 간편인증번호 로그인 화면으로 돌아간다.
                    onPinRequired: (phone) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('보안을 위해 간편인증번호로 한 번 확인해 주세요.')));
                      Navigator.pop(context, false);
                    },
                    onError: (m) {
                      if (mounted) setState(() => _error = m);
                    },
                  ),
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('또는 휴대폰 번호 인증', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ],
              // 간편인증번호 재설정: 카카오/네이버로 본인 확인(문자 인증 대신). 로그인하지 않고 새 간편인증번호 설정으로 이어진다.
              if (!_isSignup && _socialVisible()) ...[
                const Text('간편 로그인으로 본인 확인', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                SocialLoginButtons(
                  showDivider: false,
                  resetPin: true,
                  onNeedPin: (phone, token) {
                    if (!mounted) return;
                    setState(() {
                      _phone.text = phone.length == 11 ? '${phone.substring(0, 3)}-${phone.substring(3, 7)}-${phone.substring(7)}' : phone;
                      _otpToken = token;
                      _stage = _Stage.pin;
                      _error = null;
                    });
                  },
                  // 재설정 모드에서는 서버가 항상 needPin(본인 확인 토큰)만 돌려준다. 아래 둘은 오지 않지만 안전하게 막아 둔다.
                  onLoggedIn: () {},
                  onPinRequired: (_) {},
                  onError: (m) {
                    if (mounted) setState(() => _error = m);
                  },
                ),
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('또는 휴대폰 번호 인증', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              // 3) 휴대폰 번호 인증
              LabeledField(
                label: '휴대폰 번호',
                child: TextField(
                  controller: _phone,
                  autofocus: !_isSignup, // 가입 화면에서는 키보드가 위쪽 버튼을 가리지 않게 자동 포커스하지 않는다.
                  keyboardType: TextInputType.phone,
                  inputFormatters: [PhoneNumberFormatter()],
                  decoration: const InputDecoration(hintText: '010-0000-0000'),
                  onSubmitted: (_) => _busy ? null : _requestOtp(),
                ),
              ),
            ],
            if (_stage == _Stage.otp)
              LabeledField(
                label: '인증번호',
                child: TextField(
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(hintText: '6자리'),
                  onSubmitted: (_) => _busy ? null : _verifyOtp(),
                ),
              ),
            if (_stage == _Stage.pin) ...[
              LabeledField(label: '간편인증번호', child: PinInput(controller: _pin, autofocus: true)),
              const SizedBox(height: 14),
              LabeledField(label: '한 번 더 입력', child: PinInput(controller: _pin2, hint: '다시 입력')),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy
                  ? null
                  : switch (_stage) {
                      _Stage.phone => _requestOtp,
                      _Stage.otp => _verifyOtp,
                      _Stage.pin => _submitPin,
                    },
              child: _busy
                  ? const ButtonSpinner()
                  : Text(switch (_stage) {
                      _Stage.phone => '인증번호 받기',
                      _Stage.otp => '인증 확인',
                      _Stage.pin => _isSignup ? '가입하기' : '변경하기',
                    }),
            ),
          ],
        ),
      ),
    );
  }
}
