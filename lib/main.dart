import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/ad_service.dart';
import 'core/app_theme.dart';
import 'core/kakao_login.dart';
import 'screens/splash_screen.dart';
import 'state/app_content_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KakaoLogin.init(); // 모바일에서만 카카오 SDK 를 초기화한다.
  // 광고 SDK 초기화는 몇 초 걸릴 수 있어 기다리지 않고 뒤에서 진행한다. 광고 버튼을 누를 때 아직이면 그때 다시 초기화한다.
  unawaited(AdService.init());
  // 앱을 켰을 때 처음 보이는 로고(시스템 시작 화면)를 약 0.5초 보여 준 뒤 인트로 화면으로 넘어간다.
  await Future.delayed(const Duration(milliseconds: 500));
  runApp(const ProviderScope(child: RealLossClaimApp()));
}

class RealLossClaimApp extends ConsumerWidget {
  const RealLossClaimApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.read(appContentProvider); // 시작과 동시에 서버 문구를 불러온다(실패해도 기본 문구로 동작).
    return MaterialApp(
      title: '실손청구시스템',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ko', 'KR'),
        Locale('en', 'US'),
      ],
      locale: const Locale('ko', 'KR'),
      home: const SplashScreen(),
    );
  }
}
