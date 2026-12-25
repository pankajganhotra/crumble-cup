import 'package:crumblecup/ads.dart';
import 'package:crumblecup/catalog.dart';
import 'package:crumblecup/daily.dart';
import 'package:crumblecup/main.dart';
import 'package:crumblecup/purchases.dart';
import 'package:crumblecup/save.dart';
import 'package:crumblecup/sfx.dart';
import 'package:crumblecup/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_billing.dart';
import 'fake_games.dart';

void main() {
  late Save save;
  late FakeBilling play;
  late Purchases shop;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    save = Save(await SharedPreferences.getInstance());
    play = FakeBilling();
    shop = Purchases(play, save);
    await shop.start();
  });

  bool due() => interstitialDue(runs: 6, adsRemoved: save.adsRemoved, now: DateTime(2027), last: null);

  test('Premium: an ad is due after a run until it is bought, then never; the watch-for-reward ad is untouched', () async {
    expect(due(), isTrue);
    play.send([const Bought(removeAds, BuyState.paid)]);
    await Future<void>.delayed(Duration.zero);
    expect((save.adsRemoved, due()), (true, false));
    expect(Ads().rewardedReady, isFalse); // rewards stay a choice in Ads, not tied to Premium
  });

  test('Premium bought before this update is kept, and restore finds it', () async {
    play.inPlay = [const Bought(removeAds, BuyState.paid)];
    await shop.restore();
    expect((save.adsRemoved, due()), (true, false));
    expect(skus, contains('remove_ads'));
  });

  test('a Play Games name is used only while the player has none of their own', () async {
    await save.adoptPlayGamesName('Raj_Kumar★99');
    expect(save.name, 'RajKumar99');
    await save.adoptPlayGamesName('Someone Else');
    expect(save.name, 'RajKumar99');
    await save.setProfile(name: 'x!');
    expect(save.name, 'RajKumar99'); // invalid names are refused
  });

  test('Leaderboard signs in, sends the best score, then opens', () async {
    await save.finishRun(const RunTotals(940, 61, 4, 12));
    final games = GamesOffered();
    await Services(save, shop, Ads(), Sfx(save), games: games).openLeaderboard();
    expect(games.calls, ['score 940', 'open']);
  });

  testWidgets('Premium sheet shows the Play price, honest list and Restore; bought shows it is on', (t) async {
    await t.runAsync(() async {
      for (final f in ['Chonburi', 'Figtree']) {
        await (FontLoader(f)..addFont(rootBundle.load('assets/fonts/$f.ttf'))).load();
      }
    });
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final app = Services(save, shop, Ads(), Sfx(save), games: GamesOffered());
    await t.pumpWidget(MaterialApp(theme: appTheme, home: Builder(builder: (c) => TextButton(onPressed: () => showPremiumSheet(c, app), child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Get Premium for ₹149.00'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(find.textContaining('stay'), findsWidgets);
    await save.grantPaid(removeAds);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Premium is on'), findsOneWidget);
    expect(find.textContaining('Get Premium'), findsNothing);
  });
}
