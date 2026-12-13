import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/ad_service.dart';
import 'core/app_theme.dart';
import 'core/app_session.dart';
import 'core/kakao_login.dart';
import 'core/push_service.dart';
import 'screens/splash_screen.dart';
import 'screens/design/design_request_detail_screen.dart';
import 'state/account_provider.dart';
import 'state/app_content_provider.dart';
import 'state/design_session.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KakaoLogin.init(); // 모바일에서만 카카오 SDK 를 초기화한다.
  // 광고 SDK 초기화는 몇 초 걸릴 수 있어 기다리지 않고 뒤에서 진행한다. 광고 버튼을 누를 때 아직이면 그때 다시 초기화한다.
  unawaited(AdService.init());
  await PushService.init(); // Firebase 설정이 비어 있으면 아무것도 하지 않는다.
  // 앱을 켰을 때 처음 보이는 로고(시스템 시작 화면)를 약 0.5초 보여 준 뒤 인트로 화면으로 넘어간다.
  await Future.delayed(const Duration(milliseconds: 500));
  runApp(const ProviderScope(child: RealLossClaimApp()));
}

class RealLossClaimApp extends ConsumerStatefulWidget {
  const RealLossClaimApp({super.key});

  @override
  ConsumerState<RealLossClaimApp> createState() => _RealLossClaimAppState();
}

class _RealLossClaimAppState extends ConsumerState<RealLossClaimApp> {
  @override
  void initState() {
    super.initState();
    // 알림을 누르면 해당 의뢰 화면으로 이동한다.
    PushService.onOpen = (type, id) {
      if (type == 'DESIGN_REQUEST') {
        appNavigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => DesignRequestDetailScreen(requestId: id)));
      }
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => PushService.flushPendingOpen());
  }

  void _syncPush() => unawaited(PushService.setAuthToken(ref.read(designSessionProvider).token ?? AppSession.token));

  @override
  Widget build(BuildContext context) {
    ref.read(appContentProvider); // 시작과 동시에 서버 문구를 불러온다(실패해도 기본 문구로 동작).
    // 로그인(휴대폰 인증/앱 로그인) 상태가 바뀌면 푸시 기기 등록을 맞춘다.
    ref.listen(designSessionProvider, (_, __) => _syncPush());
    ref.listen(accountProvider, (_, __) => _syncPush());
    return MaterialApp(
      navigatorKey: appNavigatorKey,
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
