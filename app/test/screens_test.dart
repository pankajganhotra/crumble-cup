import 'dart:io';
import 'dart:ui' as ui;

import 'package:crumblecup/ads.dart';
import 'package:crumblecup/daily.dart';
import 'package:crumblecup/main.dart';
import 'package:crumblecup/purchases.dart';
import 'package:crumblecup/save.dart';
import 'package:crumblecup/sfx.dart';
import 'package:crumblecup/streak.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_billing.dart';
import 'fake_games.dart';

/// Renders home, player and premium sheet at phone size into build/screens/*.png (the Screens workflow uploads them).
void main() {
  final key = GlobalKey();
  Future<void> shot(WidgetTester t, String name) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.runAsync(() async {
      final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/screens/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  testWidgets('screens at 390x844', (t) async {
    await t.runAsync(() async {
      for (final f in ['Chonburi', 'Figtree']) {
        await (FontLoader(f)..addFont(rootBundle.load('assets/fonts/$f.ttf'))).load();
      }
      try {
        await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      } catch (_) {}
    });
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final save = Save(prefs);
    await save.setProfile(name: 'Asha K');
    await save.finishRun(const RunTotals(940, 61, 4, 12));
    final streak = Streak();
    final now = DateTime.now();
    for (var d = 4; d >= 0; d--) {
      if (d == 2) continue; // an open circle: the streak shows a missed day plainly
      streak.recordRound(now.subtract(Duration(days: d)));
    }
    final shop = Purchases(FakeBilling(), save);
    await shop.start();
    final app = Services(save, shop, Ads(), Sfx(save), streak: streak, games: GamesOffered());

    await t.pumpWidget(RepaintBoundary(key: key, child: CrumbleCup(app)));
    await shot(t, 'home');
    expect(find.text('Leaderboard'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Profile, Asha K'));
    await shot(t, 'player');
    expect(find.text('Sign in with Google Play Games'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pump(const Duration(milliseconds: 600));
    showPremiumSheet(t.element(find.text('Play')), app);
    await t.pump(const Duration(milliseconds: 600));
    await shot(t, 'premium');
    expect(find.text('Get Premium for ₹149.00'), findsOneWidget);
  });
}
