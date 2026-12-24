import 'package:crumblecup/ads.dart';
import 'package:crumblecup/main.dart';
import 'package:crumblecup/purchases.dart';
import 'package:crumblecup/save.dart';
import 'package:crumblecup/sfx.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_billing.dart';

/// Every screen on a small phone with large text: nothing may overflow, and back must lead home.
void main() {
  setUpAll(() async {
    // The default test font is far wider than ours and would report overflows that do not exist.
    for (final f in ['Chonburi', 'Figtree']) {
      await (FontLoader(f)..addFont(rootBundle.load('assets/fonts/$f.ttf'))).load();
    }
  });

  testWidgets('home, shop, profile, settings, play and pause fit a small phone', (t) async {
    t.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues({});
    final save = Save(await SharedPreferences.getInstance());
    final shop = Purchases(FakeBilling(), save);
    await shop.start();
    await save.addCoins(260);
    await t.pumpWidget(CrumbleCup(Services(save, shop, Ads(), Sfx(save))));
    Future<void> tick() async {
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await tick();
    await t.tap(find.text('Shop'));
    await tick();
    await t.tap(find.bySemanticsLabel('Kulhad'));
    await tick();
    await t.tap(find.text('Get it for 250'));
    await tick();
    expect(save.coins, 10);
    expect(find.text('On your counter'), findsOneWidget);
    await t.tap(find.text('Rooms'));
    await tick();
    await t.drag(find.bySemanticsLabel('Sea window'), const Offset(-300, 0));
    await tick();
    await t.tap(find.bySemanticsLabel('City lights'));
    await tick();
    expect(find.text('Buy for ₹99.00'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await tick();

    await t.tap(find.bySemanticsLabel('Profile, Barista'));
    await tick();
    await t.enterText(find.byType(TextField), 'Mina');
    await t.tap(find.byTooltip('Back'));
    await tick();
    expect(find.text('Mina'), findsOneWidget);

    await t.tap(find.byTooltip('Settings'));
    await tick();
    expect(find.text('Premium: no ads, ₹149.00'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await tick();

    await t.tap(find.text('Play'));
    await tick();
    await t.tap(find.byTooltip('Pause'));
    await tick();
    expect(find.text('Paused'), findsOneWidget);
    await t.tap(find.text('End this run'));
    await tick();
    expect(find.text('Play'), findsOneWidget);
    expect(save.runs, 1);
  });
}
