import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Testers and debug builds see Google's test ads: tapping our own real ads can get the AdMob account banned.
/// Set [live] to true in the build that goes to production, and nowhere else.
class AdUnits {
  static const live = false;
  static const rewarded = live ? 'ca-app-pub-1175295599866632/7912917361' : 'ca-app-pub-3940256099942544/5224354917';
  static const interstitial = live ? 'ca-app-pub-1175295599866632/9731422184' : 'ca-app-pub-3940256099942544/1033173712';
}

/// When an ad may follow a finished run. Pure, so the cap is unit-tested.
bool interstitialDue({required int runs, required bool adsRemoved, required DateTime now, DateTime? last}) =>
    !adsRemoved && runs > 3 && runs % 3 == 0 && (last == null || now.difference(last) >= const Duration(seconds: 90));

/// Every call swallows failure: the game must play the same offline or without ads.
class Ads extends ChangeNotifier {
  bool get rewardedReady => false;
  bool get privacyOptions => false;
  DateTime? get last => null;
  Future<void> init() async {}
  Future<bool> showRewarded() async => false;
  Future<void> showInterstitial() async {}
  Future<void> openPrivacyOptions() async {}
}

class AdMobAds extends Ads {
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  DateTime? _last;
  bool _privacyOptions = false, _started = false;
  int _retry = 0;

  @override
  bool get rewardedReady => _rewarded != null;
  @override
  bool get privacyOptions => _privacyOptions;
  @override
  DateTime? get last => _last;

  @override
  Future<void> init() async {
    try {
      await _consent();
      _privacyOptions = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;
      notifyListeners();
      await _start();
    } catch (e) {
      debugPrint('Ads init failed: $e');
    }
  }

  Future<void> _start() async {
    if (_started || !await ConsentInformation.instance.canRequestAds()) return;
    _started = true;
    await MobileAds.instance.updateRequestConfiguration(RequestConfiguration(maxAdContentRating: MaxAdContentRating.pg));
    await MobileAds.instance.initialize();
    _loadRewarded();
    _loadInterstitial();
  }

  /// Google's consent message (EEA, UK, Switzerland, some US states). Shows nothing elsewhere.
  Future<void> _consent() {
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        } catch (e) {
          debugPrint('Consent form failed: $e');
        }
        finish();
      },
      (e) {
        debugPrint('Consent update failed: ${e.message}');
        finish();
      },
    );
    return done.future;
  }

  @override
  Future<void> openPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((_) {});
    await _start();
  }

  void _loadRewarded() => RewardedAd.load(
    adUnitId: AdUnits.rewarded,
    request: const AdRequest(),
    rewardedAdLoadCallback: RewardedAdLoadCallback(
      onAdLoaded: (ad) {
        _rewarded = ad;
        _retry = 0;
        notifyListeners();
      },
      onAdFailedToLoad: (e) {
        // Offline or no fill: try again later, slower each time.
        if (_retry < 6) Timer(Duration(seconds: 15 << _retry++), _loadRewarded);
      },
    ),
  );

  void _loadInterstitial() => InterstitialAd.load(
    adUnitId: AdUnits.interstitial,
    request: const AdRequest(),
    adLoadCallback: InterstitialAdLoadCallback(onAdLoaded: (ad) => _interstitial = ad, onAdFailedToLoad: (_) => _interstitial = null),
  );

  FullScreenContentCallback<T> _closing<T extends AdWithoutView>(void Function() next) => FullScreenContentCallback<T>(
    onAdDismissedFullScreenContent: (ad) {
      ad.dispose();
      next();
    },
    onAdFailedToShowFullScreenContent: (ad, _) {
      ad.dispose();
      next();
    },
  );

  @override
  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null) return false;
    _rewarded = null;
    notifyListeners();
    final done = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = _closing(() {
      _loadRewarded();
      if (!done.isCompleted) done.complete(earned);
    });
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    final ok = await done.future;
    _last = DateTime.now();
    return ok;
  }

  @override
  Future<void> showInterstitial() async {
    final ad = _interstitial;
    if (ad == null) return _loadInterstitial();
    _interstitial = null;
    final done = Completer<void>();
    ad.fullScreenContentCallback = _closing(() {
      _loadInterstitial();
      if (!done.isCompleted) done.complete();
    });
    await ad.show();
    await done.future;
    _last = DateTime.now();
  }
}
