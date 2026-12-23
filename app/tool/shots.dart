// Web build of the real app with stand-in Play prices, for looking at every screen and taking store screenshots:
//   flutter build web -t tool/shots.dart
import 'dart:async';

import 'package:crumblecup/ads.dart';
import 'package:crumblecup/main.dart';
import 'package:crumblecup/purchases.dart';
import 'package:crumblecup/rules.dart';
import 'package:crumblecup/save.dart';
import 'package:crumblecup/sfx.dart';
import 'package:crumblecup/stage.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/fake_billing.dart';

/// The owner sets the real prices in Play Console; keep these the same.
class _Shots extends FakeBilling {
  @override
  Future<bool> buy(String sku) async {
    unawaited(Future.delayed(const Duration(milliseconds: 600), () => send([Bought(sku, BuyState.paid)])));
    return true;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final save = Save(await SharedPreferences.getInstance());
  final app = Services(save, Purchases(_Shots(), save), Ads(), Sfx(save));
  await app.shop.loadPrices();
  runApp(CrumbleCup(app));
  if ((await SharedPreferences.getInstance()).getBool('bot') ?? false) Timer.periodic(const Duration(milliseconds: 16), (_) => _thumb());
}

/// Plays the real game through real pointer events, for hands-free screenshots and video.
Offset? _at;
void _thumb() {
  Stage? stage;
  RenderBox? box;
  void look(Element e) {
    if (e.widget case final Stage s when s.control && !s.paused) {
      stage = s;
      box = e.renderObject as RenderBox?;
    }
    e.visitChildren(look);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(look);
  if (stage == null || box == null) {
    _at = null;
    return;
  }
  final run = stage!.run, k = box!.size.width / worldW;
  final next = run.fall.where((f) => !f.past).fold<Sweet?>(null, (a, f) => a == null || f.y > a.y ? f : a);
  final from = _at?.dx ?? run.cupX * k, want = (next?.x ?? run.cupX) * k;
  final to = box!.localToGlobal(Offset.zero) + Offset(from + (want - from) * .13, box!.size.height * .9);
  final send = GestureBinding.instance.handlePointerEvent;
  if (_at == null) send(PointerDownEvent(pointer: 77, position: to));
  send(PointerMoveEvent(pointer: 77, position: to));
  _at = Offset(from + (want - from) * .13, 0);
}
