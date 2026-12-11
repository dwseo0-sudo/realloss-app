import 'dart:async';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../core/version_check.dart';
import 'home_screen.dart';

/// 앱 시작 인트로. 약 1.2초간 로고/문구를 보여준 뒤 홈으로 자동 전환한다.
/// 화면을 탭하면 바로 넘어갈 수 있다.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 1200);

  /// 로고를 보여 주는 동안 버전 확인을 미리 시작해 두어, 인트로 시간이 끝난 뒤 따로 기다리지 않게 한다.
  late final Future<VersionResult?> _versionCheck = VersionCheck.check();

  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(begin: 0.85, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    unawaited(_versionCheck); // 버전 확인을 지금 시작한다(late 초기화)
    _timer = Timer(_duration, _start);
  }

  /// 시작 전에 앱 버전을 확인한다(서버 오류/네트워크 없음/응답 지연이면 그냥 진행).
  Future<void> _start() async {
    if (_navigated || !mounted) return;
    final r = await _versionCheck.timeout(const Duration(milliseconds: 1000), onTimeout: () => null);
    if (!mounted) return;
    if (r != null && (r.forceUpdate || r.updateAvailable)) {
      await VersionCheck.showDialogFor(context, r);
    }
    _goHome();
  }

  void _goHome() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        // 인트로 다음은 항상 홈이다. 로그인/회원가입은 홈의 포인트 카드 '로그인' 버튼으로 한다.
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const brand = AppColors.brand;
    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _start,
        child: SafeArea(
          child: Stack(
            children: [
              const Positioned(
                left: 0,
                right: 0,
                bottom: 36,
                child: Text(
                  '화면을 누르면 바로 시작해요',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              Center(
                child: FadeTransition(
                  opacity: _fade,
                  child: ScaleTransition(
                    scale: _scale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const BrandLogo(height: 72),
                        const SizedBox(height: 28),
                        const Text(
                          '실손보험금 청구',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '서류 작성부터 접수까지, 한 번에',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 48),
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: brand,
                            backgroundColor: AppColors.border,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
