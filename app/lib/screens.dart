import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';
import 'daily.dart';
import 'main.dart';
import 'rules.dart';
import 'save.dart';
import 'stage.dart';
import 'theme.dart';

const privacyUrl = 'https://crumble-cup.vercel.app/privacy.html';

class Avatar extends StatelessWidget {
  const Avatar(this.id, {super.key, required this.size, this.ring = true});
  final String id;
  final double size;
  final bool ring;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .1),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: greenUp,
      border: Border.all(color: ring ? gilt : greenLine, width: ring ? 2.5 : 1.5),
    ),
    child: Image.asset('assets/art/$id.webp', excludeFromSemantics: true),
  );
}

class Purse extends StatelessWidget {
  const Purse(this.coins, {super.key});
  final int coins;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$coins coins',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Coin(size: 26),
        const SizedBox(width: 7),
        Text(
          '$coins',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: milk, shadows: textShade, fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  Transform.translate(
                    offset: const Offset(-10, 0),
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Back',
                      iconSize: 28,
                      constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                      icon: const Icon(Icons.arrow_back_rounded, color: milk),
                    ),
                  ),
                  Flexible(child: Text(title, style: Theme.of(context).textTheme.headlineMedium)),
                ],
              ),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Pick an item and it goes straight onto the working counter above, bought or not.
class ShopScreen extends StatefulWidget {
  const ShopScreen(this.app, {super.key});
  final Services app;
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  Services get app => widget.app;
  Save get save => app.save;
  final run = Run(demo: true, calm: WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations);
  Kind tab = Kind.cup;
  late Item picked = save.equipped(tab);
  bool watching = false;

  @override
  void initState() {
    super.initState();
    app.shop.clearMessage();
    if (app.shop.prices.isEmpty) unawaited(app.shop.loadPrices());
    app.shop.addListener(_note);
  }

  @override
  void dispose() {
    app.shop.removeListener(_note);
    super.dispose();
  }

  void _note() {
    final m = app.shop.message;
    if (m == null || !mounted) return;
    app.shop.clearMessage();
    _say(m);
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: milk,
        content: Text(
          m,
          style: const TextStyle(fontFamily: 'Figtree', fontSize: 16, color: green, fontWeight: FontWeight.w600),
        ),
      ),
    );

  Future<void> _coins(Item i) async {
    if (await save.buyWithCoins(i)) {
      app.sfx.coin();
      _say('${i.name} is on the counter.');
    }
  }

  Future<void> _watch() async {
    setState(() => watching = true);
    final ok = await app.ads.showRewarded();
    if (ok) {
      await save.addCoins(adCoins);
      app.sfx.coin();
    }
    if (mounted) setState(() => watching = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).height * .62),
        child: ListenableBuilder(
          listenable: Listenable.merge([save, app.shop, app.ads]),
          builder: (context, _) {
            final t = Theme.of(context).textTheme;
            final look = Look(save.equipped(Kind.cup), save.equipped(Kind.sweets), save.equipped(Kind.room)).withItem(picked);
            return Column(
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Stage(run: run, look: look),
                      SafeArea(
                        bottom: false,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 6, 18, 0),
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: () => Navigator.pop(context),
                                  tooltip: 'Back',
                                  iconSize: 28,
                                  constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                                  icon: const Icon(Icons.arrow_back_rounded, color: milk, shadows: textShade),
                                ),
                                Text('Shop', style: t.headlineMedium!.copyWith(shadows: textShade)),
                                const Spacer(),
                                Purse(save.coins),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          for (final (k, n) in const [(Kind.cup, 'Cups'), (Kind.sweets, 'Sweets'), (Kind.room, 'Rooms')])
                            Expanded(
                              child: Semantics(
                                selected: tab == k,
                                button: true,
                                child: InkWell(
                                  onTap: () => setState(() {
                                    tab = k;
                                    picked = save.equipped(k);
                                  }),
                                  child: Container(
                                    height: 52,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(color: tab == k ? gilt : greenLine, width: tab == k ? 3 : 1),
                                      ),
                                    ),
                                    child: Text(n, style: t.titleMedium!.copyWith(color: tab == k ? milk : milkDim)),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SizedBox(
                        height: 116,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                          children: [
                            for (final i in catalog.where((i) => i.kind == tab))
                              _Tile(i, picked: i == picked, owned: save.owns(i), onTap: () => setState(() => picked = i)),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(picked.name, style: t.headlineMedium!.copyWith(fontSize: 26)),
                            const SizedBox(height: 2),
                            Text(picked.line, style: t.bodyMedium!.copyWith(color: milkDim)),
                            const SizedBox(height: 14),
                            SizedBox(width: double.infinity, child: _action()),
                            Center(
                              child: picked.sku == null && app.ads.rewardedReady
                                  ? PlainButton('Watch an ad, get $adCoins coins', onTap: watching ? null : _watch)
                                  : PlainButton('Restore purchases', onTap: () => app.shop.restore()),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _action() {
    final i = picked, shop = app.shop;
    if (save.equipped(i.kind) == i) return const GlazeButton('On your counter', onTap: null);
    if (save.owns(i)) return GlazeButton('Use this', onTap: () => save.equip(i));
    if (i.sku case final sku?) {
      if (shop.pending.contains(sku)) return const GlazeButton('Waiting for payment', onTap: null);
      final price = shop.prices[sku];
      return GlazeButton(price == null ? 'Not available right now' : 'Buy for $price', onTap: price == null || shop.busy != null ? null : () => shop.buy(sku));
    }
    final short = i.coins - save.coins;
    return GlazeButton(short > 0 ? '$short more coins to go' : 'Get it for ${i.coins}', leading: const Coin(), onTap: short > 0 ? null : () => _coins(i));
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.item, {required this.picked, required this.owned, required this.onTap});
  final Item item;
  final bool picked, owned;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final art = switch (item.kind) {
      Kind.cup => 'cup_${item.id}',
      Kind.sweets => sweetsArt[item.id]![0],
      Kind.room => 'room_${item.id}',
    };
    return Semantics(
      button: true,
      selected: picked,
      label: '${item.name}${owned ? ', yours' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 92,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: greenUp, borderRadius: BorderRadius.circular(20)),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: picked ? gilt : greenLine, width: picked ? 3 : 1),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: EdgeInsets.all(item.kind == Kind.room ? 0 : 12),
                  child: Image.asset(
                    'assets/art/$art.webp',
                    fit: item.kind == Kind.room ? BoxFit.cover : BoxFit.contain,
                    alignment: const Alignment(0, -.5),
                    cacheWidth: 300,
                  ),
                ),
                if (owned)
                  const Positioned(
                    right: 7,
                    bottom: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: gilt, shape: BoxShape.circle),
                      child: Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.check_rounded, size: 15, color: green),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen(this.app, {super.key});
  final Services app;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Save get save => widget.app.save;
  Services get app => widget.app;
  late final _name = TextEditingController(text: save.name);
  bool _badName = false;

  Future<void> _signIn() async {
    await app.games.signIn();
    await save.adoptPlayGamesName(await app.games.playerName());
    await app.games.submitScore(save.best);
    if (!mounted) return;
    setState(() {
      _name.text = save.name;
      _badName = false;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([save, app.streak]),
    builder: (context, _) {
      final t = Theme.of(context).textTheme;
      Widget stat(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(k, style: t.bodyLarge!.copyWith(color: milkDim)),
            ),
            Text(v, style: t.titleMedium),
          ],
        ),
      );
      return _Page(
        title: 'Profile',
        children: [
          Row(
            children: [
              Avatar(save.avatar, size: 96),
              const SizedBox(width: 18),
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 16,
                  textInputAction: TextInputAction.done,
                  style: t.headlineMedium!.copyWith(fontSize: 26),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\p{L}\p{N} ]', unicode: true))],
                  decoration: InputDecoration(
                    labelText: 'Name',
                    errorText: _badName ? '3 to 16 letters, digits or spaces' : null,
                    errorStyle: const TextStyle(fontSize: 14, color: gilt),
                    focusedErrorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: gilt, width: 2)),
                    errorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: gilt)),
                    labelStyle: const TextStyle(fontSize: 18, color: milkDim),
                    enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: greenLine)),
                    focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: gilt, width: 2)),
                    counterStyle: const TextStyle(fontSize: 14, color: milkDim),
                  ),
                  onChanged: (v) {
                    setState(() => _badName = cleanName(v) == null);
                    save.setProfile(name: v);
                  },
                ),
              ),
            ],
          ),
          if (app.games.available) ...[
            const SizedBox(height: 6),
            PlainButton(
              app.games.signedIn ? 'Signed in to Google Play Games' : 'Sign in with Google Play Games',
              onTap: app.games.signedIn ? null : _signIn,
            ),
            Text('Optional. Your best score joins the Google Play leaderboard.', style: t.bodyMedium!.copyWith(color: milkDim)),
          ],
          const SizedBox(height: 18),
          Text('Picture', style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in avatars)
                Semantics(
                  button: true,
                  selected: a == save.avatar,
                  label: 'Picture ${avatars.indexOf(a) + 1}',
                  child: GestureDetector(
                    onTap: () => save.setProfile(avatar: a),
                    child: Avatar(a, size: 60, ring: a == save.avatar),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Text('${save.best}', style: t.displayLarge),
          Text('best score', style: t.bodyLarge!.copyWith(color: milkDim)),
          const SizedBox(height: 10),
          stat('Daily streak', '${app.streak.state.shownCurrent(DateTime.now())}'),
          stat('Longest daily streak', '${app.streak.state.longest}'),
          stat('Runs', '${save.runs}'),
          stat('Sweets caught', '${save.caught}'),
          stat('Gold ones', '${save.golds}'),
          stat('Best combo', '${save.bestCombo}'),
          stat('Collection', '${save.ownedCount} of ${catalog.length}'),
          const SizedBox(height: 12),
          Text('On the counter', style: t.titleMedium),
          for (final k in Kind.values) stat(const {Kind.cup: 'Cup', Kind.sweets: 'Sweets', Kind.room: 'Room'}[k]!, save.equipped(k).name),
          const SizedBox(height: 12),
          Text('Your profile is stored on this phone only.', style: t.bodyMedium!.copyWith(color: milkDim)),
        ],
      );
    },
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.app, {super.key});
  final Services app;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Services get app => widget.app;
  String? note;

  @override
  void initState() {
    super.initState();
    app.shop
      ..clearMessage()
      ..addListener(_note);
  }

  @override
  void dispose() {
    app.shop.removeListener(_note);
    super.dispose();
  }

  void _note() {
    if (app.shop.message case final m? when mounted) setState(() => note = m);
  }

  Future<void> _reset() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: greenUp,
        title: const Text('Start over?'),
        content: const Text(
          'This clears your name, scores, coins and everything bought with coins. Google Play purchases stay yours.',
          style: TextStyle(fontSize: 17, color: milk),
        ),
        actions: [
          PlainButton('Keep my game', onTap: () => Navigator.pop(c, false)),
          PlainButton('Start over', onTap: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (yes ?? false) await app.save.reset();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.save, app.shop, app.ads]),
    builder: (context, _) {
      final t = Theme.of(context).textTheme, save = app.save, price = app.shop.prices[removeAds], waiting = app.shop.pending.contains(removeAds);
      Widget toggle(String n, bool v, void Function(bool) f) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(n, style: t.bodyLarge),
        value: v,
        onChanged: f,
        activeTrackColor: gilt,
        activeThumbColor: green,
        inactiveTrackColor: greenUp,
        inactiveThumbColor: milkDim,
      );
      Widget link(String n, VoidCallback f) => ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 54,
        title: Text(n, style: t.bodyLarge),
        trailing: const Icon(Icons.chevron_right_rounded, color: milkDim),
        onTap: f,
      );
      return _Page(
        title: 'Settings',
        children: [
          toggle('Sound', save.sound, (v) => save.setSwitches(sound: v)),
          toggle('Vibration', save.vibration, (v) => save.setSwitches(vibration: v)),
          const SizedBox(height: 20),
          link(save.adsRemoved ? 'Premium: on' : (waiting ? 'Premium: waiting for payment' : 'Premium: no ads${price == null ? '' : ', $price'}'), () => showPremiumSheet(context, app)),
          link('Restore purchases', () => app.shop.restore()),
          if (note != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(note!, style: t.bodyMedium!.copyWith(color: gilt)),
              ),
            ),
          if (app.ads.privacyOptions) link('Ad privacy choices', () => app.ads.openPrivacyOptions()),
          link('Privacy policy', () => launchUrl(Uri.parse(privacyUrl), mode: LaunchMode.externalApplication)),
          link('Licences', () => showLicensePage(context: context, applicationName: 'Crumble Cup')),
          link('Start over', _reset),
        ],
      );
    },
  );
}
