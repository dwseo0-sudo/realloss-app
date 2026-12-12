import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../core/kakao_login.dart';
import '../core/naver_login.dart';
import '../repositories/design_repository.dart' show DesignApiException;
import '../state/account_provider.dart';

/// 간편 로그인 버튼(카카오 / 네이버). 업무포털에서 켠 방식만, 모바일에서만 보인다. 둘 다 꺼져 있으면 아무것도 그리지 않는다.
/// 제공자가 인증한 휴대폰 번호를 문자 인증과 같게 취급한다.
/// 이미 가입된 번호면 로그인하고 [onLoggedIn] 을, 처음이면 [onNeedPin] 에 (번호, 인증 토큰)을 넘긴다(간편인증번호 설정으로 이어간다).
class SocialLoginButtons extends ConsumerStatefulWidget {
  final VoidCallback onLoggedIn;
  final void Function(String phone, String verifiedToken) onNeedPin;
  /// 간편인증번호를 다시 확인해야 할 때(마지막 확인 후 일정 기간 경과). 번호는 이미 기기에 저장돼 있다.
  final void Function(String phone) onPinRequired;
  final void Function(String message)? onError;
  /// 시작 전 확인(예: 개인정보 동의). false 면 시작하지 않는다.
  final bool Function()? canStart;
  /// 버튼 위에 '또는 간편 로그인' 구분선을 그릴지(화면이 자체 제목을 두면 false).
  final bool showDivider;
  /// '간편인증번호를 잊었어요' 화면용. true 면 로그인하지 않고, 제공자가 인증한 번호로 [onNeedPin](번호, 본인 확인 토큰)만 호출한다.
  final bool resetPin;
  /// 보험설계의뢰 화면용. true 면 로그인/가입 없이 제공자가 인증한 번호로 [onNeedPin](번호, 휴대폰 인증 토큰)만 호출한다.
  final bool verifyOnly;
  const SocialLoginButtons(
      {super.key, this.showDivider = true, this.resetPin = false, this.verifyOnly = false, required this.onLoggedIn, required this.onNeedPin, required this.onPinRequired, this.onError, this.canStart});

  @override
  ConsumerState<SocialLoginButtons> createState() => _SocialLoginButtonsState();
}

class _SocialLoginButtonsState extends ConsumerState<SocialLoginButtons> {
  String? _busy; // 진행 중인 제공자('kakao' / 'naver')

  @override
  void initState() {
    super.initState();
    // 켜짐/꺼짐은 서버(업무포털 설정)가 정한다. 화면에 들어올 때마다 최신 값을 받아 온다(실패하면 직전 값 유지).
    Future.microtask(() => ref.read(accountProvider.notifier).loadPublicSettings());
  }

  Future<void> _tap(String provider) async {
    if (widget.canStart != null && !widget.canStart!()) return;
    setState(() => _busy = provider);
    try {
      final notifier = ref.read(accountProvider.notifier);
      int daily = 0;
      void onDaily(int d) => daily = d;
      SocialResult result;
      if (provider == 'kakao') {
        var token = await KakaoLogin.login();
        final reset = widget.resetPin;
        final vo = widget.verifyOnly;
        try {
          result = await notifier.socialLogin(provider, token, onDaily: onDaily, resetPin: reset, verifyOnly: vo);
        } on DesignApiException catch (e) {
          if (e.status != 412) rethrow;
          // 전화번호 제공 동의가 없음: 추가 동의를 받고 한 번 더 시도한다.
          token = await KakaoLogin.requestPhoneConsent();
          result = await notifier.socialLogin(provider, token, onDaily: onDaily, resetPin: reset, verifyOnly: vo);
        }
      } else {
        final repo = ref.read(appAccountRepositoryProvider);
        final reset = widget.resetPin;
        final vo = widget.verifyOnly;
        try {
          final c = await NaverLogin.authenticate(repo);
          result = await notifier.naverLogin(ticket: c.ticket, verifier: c.verifier, onDaily: onDaily, resetPin: reset, verifyOnly: vo);
        } on NaverConsentNeeded {
          // 전화번호 제공 동의가 없음: 동의 화면을 다시 띄워 한 번 더 시도한다.
          final c = await NaverLogin.authenticate(repo, reprompt: true);
          result = await notifier.naverLogin(ticket: c.ticket, verifier: c.verifier, onDaily: onDaily, resetPin: reset, verifyOnly: vo);
        }
      }
      // 이 버튼 위젯이 그사이 화면에서 빠졌어도(상위 화면이 다시 그려지는 경우) 결과 처리는 반드시 이어간다.
      // 아래 콜백은 각자 화면이 살아 있는지 확인한다. 여기서 멈추면 간편인증번호 설정 화면으로 못 넘어간다.
      if (result.needPin) {
        widget.onNeedPin(result.phone!, result.token!);
      } else if (result.pinRequired) {
        widget.onPinRequired(result.phone ?? '');
      } else {
        if (daily > 0 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('오늘의 출석 포인트 ${daily}P 가 적립되었어요.')));
        }
        widget.onLoggedIn();
      }
    } on SocialCanceled {
      // 사용자가 닫음: 아무 것도 하지 않는다.
    } on DesignApiException catch (e) {
      widget.onError?.call(e.message);
    } catch (e) {
      // 원인 파악을 위해 오류 내용(카카오는 키 해시 포함)을 함께 보여준다. 문제가 해결되면 이 부분은 줄여도 된다.
      final detail = provider == 'kakao' ? await KakaoLogin.describeError(e) : e.toString();
      debugPrint('소셜 로그인 오류($provider): $e');
      widget.onError?.call('${provider == 'kakao' ? '카카오' : '네이버'} 로그인을 진행하지 못했어요. 잠시 후 다시 시도해 주세요.\n($detail)');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accountProvider);
    final kakao = a.kakaoLoginEnabled && KakaoLogin.available;
    final naver = a.naverLoginEnabled && NaverLogin.available;
    if (!kakao && !naver) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showDivider) ...[
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('또는 간편 로그인', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              Expanded(child: Divider()),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ],
        if (kakao)
          _Btn(
            label: '카카오로 시작하기',
            bg: const Color(0xFFFEE500),
            fg: const Color(0xFF191919),
            icon: Icons.chat_bubble,
            busy: _busy == 'kakao',
            disabled: _busy != null,
            onTap: () => _tap('kakao'),
          ),
        if (kakao && naver) const SizedBox(height: 10),
        if (naver)
          _Btn(
            label: '네이버로 시작하기',
            bg: const Color(0xFF03C75A),
            fg: Colors.white,
            icon: Icons.north_east_rounded,
            busy: _busy == 'naver',
            disabled: _busy != null,
            onTap: () => _tap('naver'),
          ),
      ],
    );
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final IconData icon;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;
  const _Btn(
      {required this.label, required this.bg, required this.fg, required this.icon, required this.busy, required this.disabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: disabled ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.6),
          disabledForegroundColor: fg.withValues(alpha: 0.7),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: busy ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg)) : Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      ),
    );
  }
}
