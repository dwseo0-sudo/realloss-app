import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../../widgets/social_login_buttons.dart';
import '../../core/kakao_login.dart';
import '../../core/naver_login.dart';
import '../../state/account_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../customer_info_screen.dart' show PhoneNumberFormatter;

/// 휴대폰 인증(OTP). 성공하면 true를 돌려주고 세션에 토큰을 저장한다.
class DesignPhoneVerifyScreen extends ConsumerStatefulWidget {
  const DesignPhoneVerifyScreen({super.key});

  @override
  ConsumerState<DesignPhoneVerifyScreen> createState() =>
      _DesignPhoneVerifyScreenState();
}

class _DesignPhoneVerifyScreenState
    extends ConsumerState<DesignPhoneVerifyScreen> {
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  /// 통신사(필수): SKT / KT / LGU / MVNO(알뜰폰)
  String? _carrier;
  static const _carriers = [
    ['SKT', 'SKT'],
    ['KT', 'KT'],
    ['LGU', 'LG U+'],
    ['MVNO', '알뜰폰'],
  ];
  bool _sent = false;
  bool _agree = false;
  bool _busy = false;

  /// 켜진 간편 로그인이 하나라도 있는지(업무포털 설정 + 모바일).
  bool _socialVisible() {
    final a = ref.read(accountProvider);
    return (a.kakaoLoginEnabled && KakaoLogin.available) || (a.naverLoginEnabled && NaverLogin.available);
  }
  String? _error;
  String? _devCode;

  @override
  void initState() {
    super.initState();
    // 간편 로그인(카카오/네이버) 켜짐 여부를 서버(업무포털 설정)에서 받아 온다.
    Future.microtask(() => ref.read(accountProvider.notifier).loadPublicSettings());
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  String get _digits => _phoneCtrl.text.replaceAll('-', '');

  Future<void> _request() async {
    if (_digits.length < 10) {
      setState(() => _error = '휴대폰 번호를 정확히 입력해주세요.');
      return;
    }
    if (!_agree) {
      setState(() => _error = '개인정보 수집·이용에 동의해 주세요.');
      return;
    }
    if (_carrier == null) {
      setState(() => _error = '통신사를 선택해주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(designRepositoryProvider).requestOtp(_digits);
      setState(() {
        _sent = true;
        _devCode = kReleaseMode ? null : res['devCode'] as String?; // 릴리스 빌드에서는 개발용 인증번호를 쓰지 않는다
        // 로컬(개발) 환경: 서버가 내려준 인증번호를 입력칸에 미리 채워둔다.
        if (_devCode != null) _codeCtrl.text = _devCode!;
      });
    } on DesignApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_codeCtrl.text.trim().length < 6) {
      setState(() => _error = '인증번호 6자리를 입력해주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(designRepositoryProvider)
          .verifyOtp(_digits, _codeCtrl.text.trim());
      ref
          .read(designSessionProvider.notifier)
          .set(res['token'] as String, _digits, _carrier);
      if (mounted) Navigator.pop(context, true);
    } on DesignApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountProvider); // 간편 로그인 켜짐/꺼짐이 바뀌면 다시 그린다.
    return Scaffold(
      appBar: AppBar(title: const Text('휴대폰 인증')),
      // 사업자 정보(로그인 화면과 같이 하단 고정, 키보드가 올라오면 숨긴다).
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
                      fit: BoxFit.scaleDown,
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
                _sent ? '인증번호를 입력해주세요' : '로그인 방법을 선택해주세요',
                subtitle: _sent
                    ? '받은 6자리 인증번호를 입력해주세요.'
                    : '개인정보 수집·이용에 동의한 뒤, 간편 로그인이나 휴대폰 번호 인증으로 시작해요. 의뢰 접수와 내 의뢰 확인에 사용해요.'),
            const SizedBox(height: 24),
            if (!_sent) ...[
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
              if (_socialVisible()) ...[
                const Text('간편 로그인', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                // 카카오/네이버가 인증한 번호를 문자 인증과 같게 취급한다(앱 로그인/가입은 하지 않는다).
                SocialLoginButtons(
                  showDivider: false,
                  verifyOnly: true,
                  canStart: () {
                    if (_agree) return true;
                    setState(() => _error = '개인정보 수집·이용에 동의해 주세요.');
                    return false;
                  },
                  onLoggedIn: () {},
                  onPinRequired: (_) {},
                  onNeedPin: (phone, token) {
                    // 통신사는 문자 인증에서만 쓰는 값이라 비워 둔다(접수 화면에서 선택).
                    ref.read(designSessionProvider.notifier).set(token, phone.replaceAll('-', ''), null);
                    if (mounted) Navigator.pop(context, true);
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
            LabeledField(
              label: '휴대폰 번호',
              child: TextField(
                controller: _phoneCtrl,
                enabled: !_sent,
                autofocus: false, // 키보드가 위쪽 버튼을 가리지 않게 자동 포커스하지 않는다.
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                // 엔터 = '인증번호 받기' 버튼
                onSubmitted: (_) {
                  if (!_busy && !_sent) _request();
                },
                inputFormatters: [PhoneNumberFormatter()],
                decoration: const InputDecoration(hintText: '010-0000-0000'),
              ),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: '통신사',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _carriers)
                    ChoiceChip(
                      label: Text(c[1]),
                      selected: _carrier == c[0],
                      onSelected: _sent ? null : (v) => setState(() => _carrier = v ? c[0] : null),
                    ),
                ],
              ),
            ),
            if (_sent) ...[
              const SizedBox(height: 18),
              LabeledField(
                label: '인증번호',
                child: TextField(
                  controller: _codeCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  // 엔터 = '인증 확인' 버튼
                  onSubmitted: (_) {
                    if (!_busy) _verify();
                  },
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(hintText: '6자리'),
                ),
              ),
              if (_devCode != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.developer_mode_rounded,
                          size: 18, color: AppColors.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('개발용 인증번호  $_devCode',
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning)),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _codeCtrl.text = _devCode!),
                        child: const Text('자동 입력'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : (_sent ? _verify : _request),
              child: _busy
                  ? const ButtonSpinner()
                  : Text(_sent ? '인증 확인' : '인증번호 받기'),
            ),
            if (_sent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _sent = false;
                          _codeCtrl.clear();
                          _error = null;
                        }),
                child: const Text('번호 다시 입력'),
              ),
          ],
        ),
      ),
    );
  }
}
