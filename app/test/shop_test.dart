import 'package:crumblecup/ads.dart';
import 'package:crumblecup/catalog.dart';
import 'package:crumblecup/purchases.dart';
import 'package:crumblecup/save.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_billing.dart';

Future<Save> open() async => Save(await SharedPreferences.getInstance());
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final kulhad = byId['kulhad']!, glass = byId['glass']!, city = byId['city']!;

  group('wallet', () {
    test('a run pays its coins once, even when it continues after an ad', () async {
      final s = await open();
      const first = RunTotals(400, 30, 1, 12), second = RunTotals(1000, 60, 3, 20);
      await s.finishRun(first);
      expect(s.coins, 20);
      await s.finishRun(second, already: first);
      expect((s.coins, s.runs, s.caught, s.golds, s.best, s.bestCombo), (50, 1, 60, 3, 1000, 20));
    });

    test('coins buy only coin items, once, and only when there are enough', () async {
      final s = await open();
      await s.addCoins(300);
      expect(await s.buyWithCoins(glass), isFalse, reason: 'sold on Play only');
      expect(await s.buyWithCoins(byId['jade']!), isFalse);
      expect(await s.buyWithCoins(kulhad), isTrue);
      expect((s.coins, s.equipped(Kind.cup).id), (50, 'kulhad'));
      expect(await s.buyWithCoins(kulhad), isFalse);
      expect(s.coins, 50);
    });

    test('everything survives a restart, and a damaged file starts fresh', () async {
      final s = await open();
      await s.addCoins(300);
      await s.buyWithCoins(kulhad);
      await s.setProfile(name: '  Someone with a long name ', avatar: 'don_pink');
      await s.setSwitches(sound: false);
      final again = await open();
      expect((again.coins, again.name, again.avatar, again.sound, again.equipped(Kind.cup).id), (50, 'Someone with a l', 'don_pink', false, 'kulhad'));
      await (await SharedPreferences.getInstance()).setString('save1', '{broken');
      expect((await open()).coins, 0);
    });

    test('an item that is not owned cannot be equipped', () async {
      final s = await open();
      await s.equip(city);
      expect(s.equipped(Kind.room).id, 'cafe');
    });
  });

  group('Google Play', () {
    late FakeBilling play;
    late Save s;
    late Purchases p;
    setUp(() async {
      play = FakeBilling();
      s = await open();
      p = Purchases(play, s);
      await p.start();
    });

    test('a paid item is saved before it is acknowledged, then equipped', () async {
      play.onFinish = (b) => expect(s.owns(glass), isTrue);
      await p.buy('cup_glass');
      expect(p.busy, 'cup_glass');
      play.send([const Bought('cup_glass', BuyState.paid, finish: true)]);
      await settle();
      expect((s.owns(glass), s.equipped(Kind.cup).id, p.busy, play.finished.join()), (true, 'glass', null, 'cup_glass'));
      expect((await open()).owns(glass), isTrue);
    });

    test('cancelled gives nothing and shows no message', () async {
      await p.buy('cup_glass');
      play.send([const Bought('cup_glass', BuyState.canceled)]);
      await settle();
      expect((s.owns(glass), p.busy, p.message), (false, null, null));
    });

    test('pending gives nothing until Play confirms, and cannot be bought twice', () async {
      await p.buy('cup_glass');
      play.send([const Bought('cup_glass', BuyState.pending)]);
      await settle();
      expect((s.owns(glass), p.pending.contains('cup_glass'), play.finished.join()), (false, true, ''));
      await p.buy('cup_glass');
      expect(play.started, ['cup_glass']);
      play.inPlay = [const Bought('cup_glass', BuyState.paid, finish: true)]; // approved while the app was closed
      await p.sync();
      expect((s.owns(glass), p.pending.length, play.finished.join()), (true, 0, 'cup_glass'));
    });

    test('a purchase lost in a crash comes back at the next launch', () async {
      play.inPlay = [const Bought('room_city', BuyState.paid, finish: true)];
      final later = Purchases(play, s);
      await later.start();
      expect((s.owns(city), play.finished.join()), (true, 'room_city'));
    });

    test('a failed acknowledgement is tried again', () async {
      play.failFinish = true;
      play.inPlay = [const Bought('room_city', BuyState.paid, finish: true)];
      await p.sync();
      expect((s.owns(city), play.finished.join()), (true, ''));
      play.failFinish = false;
      await p.sync();
      expect(play.finished, ['room_city']);
    });

    test('restore brings items back; a refund takes one away; no connection changes nothing', () async {
      play.inPlay = [const Bought('cup_glass', BuyState.paid), const Bought(removeAds, BuyState.paid)];
      await p.restore();
      expect((s.owns(glass), s.adsRemoved, p.message), (true, true, 'Restored 1 item.'));
      await s.equip(glass);
      play.inPlay = null;
      await p.restore();
      expect(s.owns(glass), isTrue);
      expect(p.message, contains('Could not reach'));
      play.inPlay = [const Bought(removeAds, BuyState.paid)];
      await p.sync();
      expect((s.owns(glass), s.equipped(Kind.cup).id, s.adsRemoved), (false, 'cobalt', true));
    });

    test('an error reports itself and re-checks what is owned', () async {
      play.inPlay = [const Bought('cup_glass', BuyState.paid)]; // "already owned" on another phone
      await p.buy('cup_glass');
      play.send([const Bought('cup_glass', BuyState.failed)]);
      await settle();
      expect((s.owns(glass), p.busy), (true, null));
    });

    test('starting over keeps what was bought on Play', () async {
      await s.grantPaid('cup_glass');
      await s.addCoins(500);
      await s.buyWithCoins(kulhad);
      await s.reset();
      expect((s.owns(glass), s.owns(kulhad), s.coins), (true, false, 0));
    });
  });

  test('every item has art and a price path, and default items are free', () {
    for (final k in Kind.values) {
      expect(defaultOf(k).free, isTrue);
    }
    expect({for (final i in catalog) i.id}.length, catalog.length);
    for (final i in catalog) {
      expect(i.coins == 0 || i.sku == null, isTrue, reason: '${i.id} must not have two prices');
      if (i.kind == Kind.sweets) expect(sweetsArt[i.id], hasLength(6));
    }
  });

  test('ads between runs are capped', () {
    final now = DateTime(2027);
    bool due(int runs, {bool off = false, int? ago}) => interstitialDue(
      runs: runs,
      adsRemoved: off,
      now: now,
      last: ago == null ? null : now.subtract(Duration(seconds: ago)),
    );
    expect([for (var i = 0; i < 10; i++) due(i)], [false, false, false, false, false, false, true, false, false, true]);
    expect(due(6, off: true), isFalse);
    expect(due(6, ago: 60), isFalse);
    expect(due(6, ago: 90), isTrue);
  });
}
