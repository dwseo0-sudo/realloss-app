import 'dart:async' show unawaited;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/ad_service.dart';
import '../core/app_session.dart';
import '../core/push_service.dart';
import '../repositories/app_account_repository.dart';
import '../repositories/design_repository.dart' show DesignApiException;

/// 모바일 앱 계정/포인트 상태. 휴대폰 번호만 기기에 저장하고, 로그인 토큰은 메모리에만 둔다.
class AccountState {
  final String? savedPhone; // 이 기기에서 가입/로그인한 번호(숫자만)
  final bool loggedIn;
  final int balance;
  final bool chargeEnabled; // 서버가 정한 청구 포인트 차감 여부(표시용 - 실제 차감은 서버가 결정)
  final int pagePrice;
  final bool adEnabled;
  final int adMin;
  final int adMax;
  final int adRemaining;
  final int adDailyLimit;
  final int signupPoints;
  final int dailyPoints;
  final bool loginRequired; // 서버가 정한 '보험금 청구 로그인 필수' 여부(공개 설정 API)
  final bool kakaoLoginEnabled; // 업무포털에서 켠 소셜 로그인(공개 설정 API)
  final bool naverLoginEnabled;
  final bool adAvailable; // 광고 보상이 켜져 있고 사용 중인 광고 단위가 있는지(서버가 판단)

  const AccountState({
    this.savedPhone,
    this.loggedIn = false,
    this.balance = 0,
    this.chargeEnabled = false,
    this.pagePrice = 50,
    this.adEnabled = false,
    this.adMin = 5,
    this.adMax = 10,
    this.adRemaining = 0,
    this.adDailyLimit = 0,
    this.signupPoints = 0,
    this.dailyPoints = 0,
    this.adAvailable = false,
    this.loginRequired = false,
    this.kakaoLoginEnabled = false,
    this.naverLoginEnabled = false,
  });

  AccountState fromServer(Map<String, dynamic> m) => AccountState(
        savedPhone: savedPhone,
        loggedIn: true,
        balance: (m['balance'] as num?)?.toInt() ?? balance,
        chargeEnabled: m['chargeEnabled'] == true,
        pagePrice: (m['pagePrice'] as num?)?.toInt() ?? pagePrice,
        adEnabled: m['adEnabled'] == true,
        adMin: (m['adPointsMin'] as num?)?.toInt() ?? adMin,
        adMax: (m['adPointsMax'] as num?)?.toInt() ?? adMax,
        adRemaining: (m['adRemaining'] as num?)?.toInt() ?? 0,
        adDailyLimit: (m['adDailyLimit'] as num?)?.toInt() ?? adDailyLimit,
        signupPoints: (m['signupPoints'] as num?)?.toInt() ?? signupPoints,
        dailyPoints: (m['dailyPoints'] as num?)?.toInt() ?? dailyPoints,
        adAvailable: m['adAvailable'] == true,
        loginRequired: m['loginRequired'] == true || loginRequired,
        kakaoLoginEnabled: kakaoLoginEnabled,
        naverLoginEnabled: naverLoginEnabled,
      );

  AccountState withPhone(String? p) => AccountState(
        savedPhone: p,
        loggedIn: loggedIn,
        balance: balance,
        chargeEnabled: chargeEnabled,
        pagePrice: pagePrice,
        adEnabled: adEnabled,
        adMin: adMin,
        adMax: adMax,
        adRemaining: adRemaining,
        adDailyLimit: adDailyLimit,
        signupPoints: signupPoints,
        dailyPoints: dailyPoints,
        adAvailable: adAvailable,
        loginRequired: loginRequired,
        kakaoLoginEnabled: kakaoLoginEnabled,
        naverLoginEnabled: naverLoginEnabled,
      );

  /// 공개 설정(로그인 전에도 받는 값)을 반영한다. 로그인 상태와 포인트 값은 그대로 둔다.
  AccountState withPublic(
          {required bool loginRequired, required bool chargeEnabled, required int pagePrice, bool? kakaoLogin, bool? naverLogin}) => AccountState(
        savedPhone: savedPhone,
        loggedIn: loggedIn,
        balance: balance,
        chargeEnabled: chargeEnabled,
        pagePrice: pagePrice,
        adEnabled: adEnabled,
        adMin: adMin,
        adMax: adMax,
        adRemaining: adRemaining,
        adDailyLimit: adDailyLimit,
        signupPoints: signupPoints,
        dailyPoints: dailyPoints,
        adAvailable: adAvailable,
        loginRequired: loginRequired,
        kakaoLoginEnabled: kakaoLogin ?? kakaoLoginEnabled,
        naverLoginEnabled: naverLogin ?? naverLoginEnabled,
      );

  /// 보험사 [insurerCount]곳에 서류 [pages]장을 보낼 때 필요한 포인트(표시용).
  int costFor(int pages, int insurerCount) =>
      chargeEnabled ? pages * insurerCount * pagePrice : 0;
}

/// 광고 한 번의 결과. [watched] 는 사용자가 보상 조건을 채웠는지, [granted] 는 서버가 확정해 적립한 포인트(검증 전이면 0).
class AdOutcome {
  final bool watched;
  final int granted;
  const AdOutcome(this.watched, this.granted);
}

/// 소셜 로그인 결과.
class SocialResult {
  final bool loggedIn;
  final bool needPin; // 처음 쓰는 번호(간편인증번호 설정 후 가입)
  final bool pinRequired; // 간편인증번호를 다시 확인해야 함
  final String? phone;
  final String? token; // needPin 일 때: 휴대폰 인증 토큰
  const SocialResult._(this.loggedIn, this.needPin, this.pinRequired, this.phone, this.token);
  const SocialResult.loggedIn() : this._(true, false, false, null, null);
  const SocialResult.needPin(String phone, String token) : this._(false, true, false, phone, token);
  const SocialResult.pinRequired(String phone) : this._(false, false, true, phone, null);
}

class AccountNotifier extends StateNotifier<AccountState> {
  AccountNotifier(this._repo) : super(const AccountState());

  final AppAccountRepository _repo;
  static const _phoneKey = 'app_account_phone';

  /// 로그인 필수/차감 여부를 서버에서 받아 온다(로그인 전에도). 실패해도 앱 사용은 막지 않는다(서버가 제출 때 다시 검사한다).
  Future<void> loadPublicSettings() async {
    try {
      final m = await _repo.publicSettings();
      state = state.withPublic(
        loginRequired: m['loginRequired'] == true,
        chargeEnabled: m['chargeEnabled'] == true,
        pagePrice: (m['pagePrice'] as num?)?.toInt() ?? state.pagePrice,
        kakaoLogin: m['kakaoLoginEnabled'] == true,
        naverLogin: m['naverLoginEnabled'] == true,
      );
    } catch (_) {}
  }

  Future<void> loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    state = state.withPhone(prefs.getString(_phoneKey));
  }

  Future<void> _savePhone(String phone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_phoneKey, phone);
  }

  /// 가입. 반환값: {signupGranted, dailyGranted}
  Future<Map<String, int>> register(
      {required String otpToken, required String phone, required String pin}) async {
    final r = await _repo.register(otpToken: otpToken, phone: phone, pin: pin);
    AppSession.token = r['token'] as String?;
    await _savePhone(phone);
    state = state.withPhone(phone).fromServer(r);
    return {
      'signupGranted': (r['signupGranted'] as num?)?.toInt() ?? 0,
      'dailyGranted': (r['dailyGranted'] as num?)?.toInt() ?? 0,
    };
  }

  /// 간편인증번호로 로그인. 반환값: 오늘 적립된 로그인 포인트
  Future<int> login(String phone, String pin) async {
    final r = await _repo.login(phone, pin);
    AppSession.token = r['token'] as String?;
    await _savePhone(phone);
    state = state.withPhone(phone).fromServer(r);
    return (r['dailyGranted'] as num?)?.toInt() ?? 0;
  }

  /// 카카오/네이버 로그인([provider]: 'kakao' / 'naver'). 결과는 [SocialResult]:
  /// - 로그인 완료(이미 가입된 번호, 간편인증번호를 최근에 확인함)
  /// - 처음 쓰는 번호: 휴대폰 인증을 마친 것과 같으므로 간편인증번호를 정해 [register] 로 가입
  /// - 간편인증번호 확인이 오래됨(서버 설정 기간 경과): 이 번호를 저장해 두고 간편인증번호 로그인으로 보낸다
  /// [resetPin]: '간편인증번호를 잊었어요' 화면에서 쓴다. 로그인하지 않고 항상 [SocialResult.needPin](본인 확인 토큰)만 돌려준다.
  Future<SocialResult> socialLogin(String provider, String accessToken, {void Function(int daily)? onDaily, bool resetPin = false, bool verifyOnly = false}) async {
    return _applySocial(await _repo.socialLogin(provider, accessToken, resetPin: resetPin, verifyOnly: verifyOnly), onDaily);
  }

  /// 네이버 로그인(서버 방식): 브라우저 로그인을 마친 ticket 과 codeVerifier 로 로그인 결과를 받는다.
  Future<SocialResult> naverLogin({required String ticket, required String verifier, void Function(int daily)? onDaily, bool resetPin = false, bool verifyOnly = false}) async =>
      _applySocial(await _repo.naverRedeem(ticket, verifier, resetPin: resetPin, verifyOnly: verifyOnly), onDaily);

  Future<SocialResult> _applySocial(Map<String, dynamic> r, void Function(int daily)? onDaily) async {
    final phone = r['phone'] as String?;
    if (r['needPin'] == true) {
      return SocialResult.needPin(phone!, r['token'] as String);
    }
    if (r['pinRequired'] == true) {
      if (phone != null) {
        await _savePhone(phone);
        state = state.withPhone(phone);
      }
      return SocialResult.pinRequired(phone ?? '');
    }
    AppSession.token = r['token'] as String?;
    if (phone != null) await _savePhone(phone);
    state = state.withPhone(phone ?? state.savedPhone).fromServer(r);
    onDaily?.call((r['dailyGranted'] as num?)?.toInt() ?? 0);
    return const SocialResult.loggedIn();
  }

  Future<void> resetPin({required String otpToken, required String phone, required String pin}) =>
      _repo.resetPin(otpToken: otpToken, phone: phone, pin: pin);

  Future<void> refresh() async {
    if (!state.loggedIn) return;
    try {
      state = state.fromServer(await _repo.me());
    } on DesignApiException catch (e) {
      if (e.isUnauthorized) logout(keepPhone: true);
    }
  }

  /// 보상형 광고 한 번: 서버 세션 생성 -> 광고 표시 -> (보상 조건을 채웠으면) 서버 검증 결과 대기.
  /// 오류는 DesignApiException.
  Future<AdOutcome> watchAd() async {
    final session = await _repo.createAdSession();
    final id = session['sessionId'] as String;
    final earned = await AdService.showRewarded(
        adUnitId: session['adUnitId'] as String, sessionId: id, userId: session['userId'] as String);
    if (!earned) return const AdOutcome(false, 0); // 끝까지 보지 않고 닫음 - 포인트 없음
    // Google 의 서버 측 검증 콜백이 서버에 도착하기까지 잠시 기다린다(최대 약 20초).
    for (var i = 0; i < 10; i++) {
      await Future.delayed(const Duration(seconds: 2));
      final r = await _repo.adSessionStatus(id);
      final status = r['status'] as String?;
      if (status == 'REWARDED') {
        state = state.fromServer(r);
        return AdOutcome(true, (r['granted'] as num?)?.toInt() ?? 0);
      }
      if (status == 'REJECTED' || status == 'EXPIRED') return const AdOutcome(true, 0);
    }
    return const AdOutcome(true, 0); // 아직 도착 전: 도착하면 서버가 자동으로 적립하며, 내 정보를 다시 열면 반영된다.
  }

  void logout({bool keepPhone = true}) {
    unawaited(PushService.unregister()); // 토큰이 유효할 때(아래에서 지우기 전에) 이 기기의 푸시 등록을 서버에서 지운다.
    AppSession.token = null;
    state = AccountState(
      savedPhone: keepPhone ? state.savedPhone : null,
      loginRequired: state.loginRequired,
      kakaoLoginEnabled: state.kakaoLoginEnabled,
      naverLoginEnabled: state.naverLoginEnabled,
      chargeEnabled: state.chargeEnabled,
      pagePrice: state.pagePrice,
    );
  }

  /// 회원 탈퇴. 성공하면 이 기기의 로그인 정보도 지운다. 실패하면 DesignApiException.
  Future<void> withdraw(String pin) async {
    await _repo.withdraw(pin);
    await forgetDevice();
  }

  /// 이 기기에서 계정 정보(번호)를 지운다(다른 번호로 가입/로그인하려는 경우).
  Future<void> forgetDevice() async {
    AppSession.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_phoneKey);
    state = AccountState(
      loginRequired: state.loginRequired,
      kakaoLoginEnabled: state.kakaoLoginEnabled,
      naverLoginEnabled: state.naverLoginEnabled,
      chargeEnabled: state.chargeEnabled,
      pagePrice: state.pagePrice,
    );
  }
}

final appAccountRepositoryProvider = Provider((ref) => AppAccountRepository());

final accountProvider = StateNotifierProvider<AccountNotifier, AccountState>(
    (ref) => AccountNotifier(ref.read(appAccountRepositoryProvider)));
