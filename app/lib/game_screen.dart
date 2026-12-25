import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ads.dart';
import 'catalog.dart';
import 'daily.dart';
import 'main.dart';
import 'rules.dart';
import 'save.dart';
import 'screens.dart';
import 'stage.dart';
import 'theme.dart';

enum Phase { home, play, paused, over }

class GameScreen extends StatefulWidget {
  const GameScreen(this.app, {super.key});
  final Services app;
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Services get app => widget.app;
  Save get save => app.save;
  Phase phase = Phase.home;
  late Run run = _demo();
  bool busy = false;
  int bestBefore = 0;
  RunTotals? booked;
  final _hud = ValueNotifier((0, 0, 3));
  late final _life = AppLifecycleListener(onInactive: _pause, onHide: _pause);

  bool get _calm => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
  Run _demo() => Run(demo: true, calm: _calm);

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    _hud.dispose();
    super.dispose();
  }

  void _pause() {
    if (phase == Phase.play && !run.over) setState(() => phase = Phase.paused);
  }

  void _start() {
    booked = null;
    bestBefore = save.best;
    run = Run(calm: _calm, onEvent: _event);
    _hud.value = (0, 0, 3);
    setState(() => phase = Phase.play);
  }

  void _event(Ev e) {
    switch (e) {
      case Ev.caught:
        app.sfx.caught(run.combo);
      case Ev.gold:
        app.sfx.gold();
      case Ev.missed:
        app.sfx.missed();
      case Ev.over:
        final now = RunTotals(run.score, run.caught, run.golds, run.bestCombo);
        unawaited(save.finishRun(now, already: booked));
        final coins = app.streak.recordRound();
        if (coins > 0) unawaited(save.addCoins(coins));
        unawaited(app.games.submitScore(save.best));
        booked = now;
        Future.delayed(const Duration(milliseconds: 650), () {
          if (mounted && phase == Phase.play && run.over) setState(() => phase = Phase.over);
        });
    }
  }

  /// Leaving from pause ends the run there, and what was caught still counts.
  Future<void> _quit() async {
    final now = RunTotals(run.score, run.caught, run.golds, run.bestCombo);
    await save.finishRun(now, already: booked);
    booked = now;
    if (mounted) _home();
  }

  Future<void> _leave({required bool again}) async {
    if (busy) return;
    setState(() => busy = true);
    if (again && interstitialDue(runs: save.runs, adsRemoved: save.adsRemoved, now: DateTime.now(), last: app.ads.last)) {
      await app.ads.showInterstitial();
    }
    if (!mounted) return;
    busy = false;
    again ? _start() : _home();
  }

  void _home() => setState(() {
    run = _demo();
    phase = Phase.home;
  });

  Future<void> _continue() async {
    setState(() => busy = true);
    final ok = await app.ads.showRewarded();
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok && run.resume()) phase = Phase.paused; // a breath before the sweets fall again
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: phase == Phase.home,
    onPopInvokedWithResult: (popped, _) {
      if (popped) return;
      if (phase == Phase.play) return _pause();
      if (phase == Phase.paused) return setState(() => phase = Phase.play);
      _leave(again: false);
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([save, app.ads, app.streak]),
      builder: (context, _) {
        final look = Look(save.equipped(Kind.cup), save.equipped(Kind.sweets), save.equipped(Kind.room));
        return AnnotatedRegion(
          // The light preset paints the navigation bar black.
          value: SystemUiOverlayStyle.light.copyWith(systemNavigationBarColor: Colors.transparent, systemNavigationBarContrastEnforced: false),
          child: Scaffold(
            body: Center(
              child: ConstrainedBox(
                // On a tablet the counter keeps phone proportions.
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).height * .62),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Stage(
                      run: run,
                      look: look,
                      control: phase == Phase.play,
                      paused: phase == Phase.paused || (phase == Phase.over && busy) || !(ModalRoute.isCurrentOf(context) ?? true),
                      onTick: () => _hud.value = (run.score, run.mult, run.lives),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: KeyedSubtree(key: ValueKey(phase), child: _layer(context, look)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _layer(BuildContext context, Look look) => switch (phase) {
    Phase.home => _HomeLayer(app: app, onPlay: _start, open: _open),
    Phase.play => _Hud(state: _hud, life: look.sprites[1], onPause: _pause),
    Phase.paused => _Dim(
      children: [
        Text('Paused', style: Theme.of(context).textTheme.headlineMedium!.copyWith(fontSize: 48)),
        const SizedBox(height: 6),
        Text('${run.score} points so far', style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 28),
        GlazeButton('Keep playing', big: true, onTap: () => setState(() => phase = Phase.play)),
        const SizedBox(height: 8),
        PlainButton('Settings', onTap: () => _open(SettingsScreen(app))),
        PlainButton('End this run', onTap: _quit),
      ],
    ),
    Phase.over => _Dim(
      children: [
        Semantics(
          liveRegion: true,
          label: '${run.score} points',
          excludeSemantics: true,
          child: FittedBox(child: Text('${run.score}', style: Theme.of(context).textTheme.displayLarge!.copyWith(fontSize: 112))),
        ),
        Text(run.score > bestBefore ? 'Your best run yet' : 'Your best is ${save.best}', style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 14),
        if (coinsFor(run.score) > 0)
              Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Coin(),
            const SizedBox(width: 8),
            Text('+${coinsFor(run.score)} coins', style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 26),
        GlazeButton('Play again', big: true, onTap: busy ? null : () => _leave(again: true)),
        const SizedBox(height: 8),
        if (!run.continued && app.ads.rewardedReady) PlainButton('Watch an ad for one more life', onTap: busy ? null : _continue),
        PlainButton('Back to the counter', onTap: busy ? null : () => _leave(again: false)),
      ],
    ),
  };
}

class _Dim extends StatelessWidget {
  const _Dim({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xC40D1A14),
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(children: children),
        ),
      ),
    ),
  );
}

class _Hud extends StatelessWidget {
  const _Hud({required this.state, required this.life, required this.onPause});
  final ValueNotifier<(int, int, int)> state;
  final String life;
  final VoidCallback onPause;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 14, 0),
        child: ValueListenableBuilder(
          valueListenable: state,
          builder: (context, s, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 108,
                  height: 52,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: onPause,
                    tooltip: 'Pause',
                    iconSize: 34,
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                    color: milk,
                    icon: const Icon(Icons.pause_rounded, shadows: textShade),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    FittedBox(
                      child: Text(
                        '${s.$1}',
                        style: const TextStyle(fontFamily: display, fontSize: 62, height: 1.1, color: milk, shadows: textShade),
                      ),
                    ),
                    Text(
                      s.$2 > 1 ? 'x${s.$2}' : '',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: gilt, shadows: textShade),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: '${s.$3} misses left',
                child: SizedBox(
                  width: 108,
                  height: 52,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 3; i++)
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 250),
                          opacity: i < 3 - s.$3 ? .25 : 1,
                          child: Padding(padding: const EdgeInsets.only(left: 3), child: Image.asset('assets/art/$life.webp', width: 32, height: 32)),
                        ),
                    ],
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

class _HomeLayer extends StatelessWidget {
  const _HomeLayer({required this.app, required this.onPlay, required this.open});
  final Services app;
  final VoidCallback onPlay;
  final Future<void> Function(Widget) open;
  @override
  Widget build(BuildContext context) {
    final save = app.save, t = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xD00D1A14), Color(0x800D1A14), Color(0x000D1A14)],
          stops: [0, .45, .68],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Profile, ${save.name}',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(32),
                        onTap: () => open(ProfileScreen(app)),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: [
                              Avatar(save.avatar, size: 46),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  save.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.titleMedium!.copyWith(shadows: textShade),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Purse(save.coins),
                  IconButton(
                    onPressed: () => open(SettingsScreen(app)),
                    tooltip: 'Settings',
                    iconSize: 28,
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                    color: milk,
                    icon: const Icon(Icons.tune_rounded, shadows: textShade),
                  ),
                ],
              ),
            ),
            // Scales down on short screens so the cup below always stays in view.
            Expanded(
              flex: 13,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 344,
                    child: Column(
                      children: [
                        Text(
                          'Crumble\nCup',
                          textAlign: TextAlign.center,
                          style: t.displayLarge!.copyWith(shadows: textShade),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            'Slide the cup with your thumb. Catch everything that falls.',
                            textAlign: TextAlign.center,
                            style: t.bodyLarge!.copyWith(shadows: textShade),
                          ),
                        ),
                        const SizedBox(height: 24),
                        GlazeButton('Play', big: true, onTap: onPlay),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            PlainButton('Shop', onTap: () => open(ShopScreen(app))),
                            if (app.games.available) PlainButton('Leaderboard', onTap: app.openLeaderboard),
                          ],
                        ),
                        if (save.best > 0) Text('Best ${save.best}', style: t.bodyLarge!.copyWith(shadows: textShade)),
                        const SizedBox(height: 18),
                        StreakStrip(app.streak),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Spacer(flex: 7),
          ],
        ),
      ),
    );
  }
}
