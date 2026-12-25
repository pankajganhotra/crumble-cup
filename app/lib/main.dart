import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ads.dart';
import 'game_screen.dart';
import 'purchases.dart';
import 'play_games.dart';
import 'save.dart';
import 'sfx.dart';
import 'streak.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Chonburi', 'Figtree'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final save = Save(await SharedPreferences.getInstance());
  final streak = Streak()..load(await SharedPreferences.getInstance());
  final app = Services(save, Purchases(kIsWeb ? null : PlayBilling(), save), kIsWeb ? Ads() : AdMobAds(), Sfx(save), streak: streak);
  runApp(CrumbleCup(app));
  // None of these hold up the game.
  unawaited(app.sfx.load());
  unawaited(app.shop.start());
  unawaited(app.ads.init());
  unawaited(app.games.refresh().then((_) => app.games.submitScore(save.best)));
}

class Services {
  Services(this.save, this.shop, this.ads, this.sfx, {Streak? streak, PlayGames? games}) : streak = streak ?? Streak(), games = games ?? PlayGames.instance;
  final Save save;
  final Purchases shop;
  final Ads ads;
  final Sfx sfx;
  final Streak streak;
  final PlayGames games;

  /// Signs in if needed, sends the best score so far, then opens the leaderboard.
  Future<void> openLeaderboard() async {
    if (!games.signedIn) await games.signIn();
    if (!games.signedIn) return;
    await games.submitScore(save.best);
    await games.showLeaderboard();
  }
}

class CrumbleCup extends StatefulWidget {
  const CrumbleCup(this.app, {super.key});
  final Services app;
  @override
  State<CrumbleCup> createState() => _CrumbleCupState();
}

class _CrumbleCupState extends State<CrumbleCup> {
  // A payment approved while the app was in the background shows up here.
  late final _life = AppLifecycleListener(onResume: () => unawaited(widget.app.shop.sync()));

  @override
  void initState() {
    super.initState();
    _life;
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Crumble Cup',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    // Big system text is honoured up to 1.3x, where every screen still fits a small phone.
    builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child!),
    home: GameScreen(widget.app),
  );
}
