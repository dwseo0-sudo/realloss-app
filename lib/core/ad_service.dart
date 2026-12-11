import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../repositories/design_repository.dart' show DesignApiException;
import 'platform_features.dart';

/// 보상형 광고(AdMob). 모바일(Android/iOS)에서만 동작한다.
///
/// 포인트는 광고를 "끝까지 봤을 때" Google 이 서버로 보내는 서버 측 검증(SSV) 콜백으로만 지급된다.
/// 앱이 서버에 "봤다"고 알려도 포인트가 늘지 않는다. 이 클래스는 광고를 보여 주는 일만 한다.
///
/// 광고 단위 ID 는 서버(포털 > 광고 관리)가 광고 세션을 만들 때 골라서 내려 준다(여러 개 중 하나).
/// 디버그 빌드에서는 서버 값과 무관하게 Google 테스트 광고만 쓴다(개발 중 실광고 노출/클릭은 계정 정지 사유가 될 수 있다).
/// 이때 서버 검증을 통과해 포인트까지 받으려면 포털의 광고 단위 ID 도 테스트 ID 로 등록해 두어야 한다.
class AdService {
  AdService._();

  /// Google 공식 테스트 보상형 광고 단위 ID(Android / iOS 가 서로 다르다).
  static String get testRewardedUnitId =>
      !kIsWeb && Platform.isIOS ? 'ca-app-pub-3940256099942544/1712485313' : 'ca-app-pub-3940256099942544/5224354917';

  static bool _initialized = false;

  /// 모바일에서만 광고를 쓴다(Windows 앱에는 광고/포인트 없음).
  static bool get available => PlatformFeatures.isMobile;

  /// 앱 시작 때 한 번 부른다. 실패해도 앱 사용에는 영향이 없다.
  static Future<void> init() async {
    if (!available || _initialized) return;
    try {
      await MobileAds.instance.initialize().timeout(const Duration(seconds: 8));
      _initialized = true;
    } catch (_) {
      // 광고 초기화 실패: 광고 버튼을 눌렀을 때 다시 시도한다.
    }
  }

  /// 광고를 불러와 보여 주고, 사용자가 보상 조건을 채웠으면 true, 중간에 닫았으면 false.
  /// 광고를 불러오지 못하면 [DesignApiException] 으로 안내 문구를 던진다. (포인트 지급은 서버가 따로 확정한다)
  static Future<bool> showRewarded(
      {required String adUnitId, required String sessionId, required String userId}) async {
    if (!available) return false;
    if (!_initialized) {
      await init();
      if (!_initialized) throw DesignApiException(0, '광고를 준비하지 못했어요. 잠시 후 다시 시도해주세요.');
    }
    final unit = kDebugMode ? testRewardedUnitId : adUnitId;
    final result = Completer<bool>();
    var earned = false;

    void finish(bool v) {
      if (!result.isCompleted) result.complete(v);
    }

    RewardedAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          // 서버가 이 시청을 어떤 계정/세션의 것인지 알아보게 하는 값이다(SSV 콜백에 그대로 실려 온다).
          ad.setServerSideOptions(ServerSideVerificationOptions(userId: userId, customData: sessionId));
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (a) {
              a.dispose();
              finish(earned);
            },
            onAdFailedToShowFullScreenContent: (a, error) {
              a.dispose();
              if (!result.isCompleted) {
                result.completeError(DesignApiException(0, '광고를 보여주지 못했어요. 잠시 후 다시 시도해주세요.'));
              }
            },
          );
          ad.show(onUserEarnedReward: (_, __) => earned = true);
        },
        onAdFailedToLoad: (error) {
          if (!result.isCompleted) {
            result.completeError(DesignApiException(0, '지금은 보여드릴 광고가 없어요. 잠시 후 다시 시도해주세요.'));
          }
        },
      ),
    );

    return result.future.timeout(
      const Duration(minutes: 3),
      onTimeout: () => throw DesignApiException(0, '광고를 불러오는 데 시간이 오래 걸려요. 다시 시도해주세요.'),
    );
  }
}
