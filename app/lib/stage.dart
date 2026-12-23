import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'rules.dart';
import 'theme.dart';

/// Decoded sprites, shared by every stage. A look loads only when it is first shown.
class Art {
  static final _img = <String, ui.Image>{};
  static ui.Image? get(String n) => _img[n];

  static Future<void> load(Iterable<String> names) => Future.wait(
    names.where((n) => !_img.containsKey(n)).map((n) async {
      final data = await rootBundle.load('assets/art/$n.webp');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _img[n] = (await codec.getNextFrame()).image;
    }),
  );
}

/// What the player has on the counter.
class Look {
  const Look(this.cup, this.sweets, this.room);
  final Item cup, sweets, room;
  List<String> get sprites => sweetsArt[sweets.id]!;
  String get cupArt => 'cup_${cup.id}';
  Future<void> load() => Art.load([cupArt, ...sprites]);
  Look withItem(Item i) => Look(i.kind == Kind.cup ? i : cup, i.kind == Kind.sweets ? i : sweets, i.kind == Kind.room ? i : room);
  @override
  bool operator ==(Object other) => other is Look && other.cup == cup && other.sweets == sweets && other.room == room;
  @override
  int get hashCode => Object.hash(cup, sweets, room);
}

/// The room, the counter and the running game. Drag anywhere on it to move the cup.
class Stage extends StatefulWidget {
  const Stage({super.key, required this.run, required this.look, this.paused = false, this.onTick, this.control = false});
  final Run run;
  final Look look;
  final bool paused, control;
  final VoidCallback? onTick;
  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick)..start();
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;

  /// The last look whose pictures are decoded; it stays on screen while a new one loads.
  Look? _shown;

  @override
  void initState() {
    super.initState();
    _ticker;
    _load();
  }

  @override
  void didUpdateWidget(Stage old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look) _load();
  }

  Future<void> _load() async {
    final want = widget.look;
    await want.load();
    if (mounted && want == widget.look) setState(() => _shown = want);
  }

  void _tick(Duration now) {
    final dt = min(.033, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (widget.paused || _shown == null || dt <= 0) return;
    widget.run.step(dt);
    widget.onTick?.call();
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      widget.run.h = c.maxHeight / c.maxWidth * worldW;
      void move(Offset p) {
        if (widget.control && !widget.paused) widget.run.moveTo(p.dx / c.maxWidth * worldW);
      }

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => move(e.localPosition),
        onPointerMove: (e) => move(e.localPosition),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                layoutBuilder: (a, b) => Stack(fit: StackFit.expand, children: [...b, ?a]),
                child: Image.asset(
                  'assets/art/room_${widget.look.room.id}.webp',
                  key: ValueKey(widget.look.room.id),
                  fit: BoxFit.cover,
                  alignment: Alignment(widget.look.room.id == 'cafe' ? .24 : 0, 1),
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment(0, -.45), colors: [Color(0xCC0D1A14), Color(0x000D1A14)]),
                ),
              ),
              if (_shown case final look?) RepaintBoundary(child: CustomPaint(painter: _Painter(widget.run, look, _frame))),
            ],
          ),
        ),
      );
    },
  );
}

class _Painter extends CustomPainter {
  _Painter(this.run, this.look, Listenable repaint) : super(repaint: repaint);
  final Run run;
  final Look look;
  static final _sprite = Paint()..filterQuality = FilterQuality.medium;

  void _draw(Canvas c, ui.Image i, Rect to, [double alpha = 1]) => c.drawImageRect(
    i,
    Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()),
    to,
    alpha >= 1
        ? _sprite
        : (Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1))),
  );

  void _sweet(Canvas c, int kind, double x, double y, double a, double p, [double sy = 1]) {
    c.save();
    c.translate(x, y);
    c.scale(1, sy * (.9 + .1 * cos(p)));
    if (kind == goldKind) {
      c.drawCircle(
        Offset.zero,
        sweetR * 1.9,
        Paint()..shader = ui.Gradient.radial(Offset.zero, sweetR * 1.9, const [Color(0xB0FFDF8F), Color(0xB0FFDF8F), Color(0x00FFDF8F)], const [0, .37, 1]),
      );
    }
    c.rotate(a);
    _draw(c, Art.get(look.sprites[kind])!, Rect.fromCircle(center: Offset.zero, radius: sweetR));
    c.restore();
  }

  @override
  void paint(Canvas c, Size size) {
    final g = run, h = g.h;
    c.scale(size.width / worldW);
    final cup = Art.get(look.cupArt)!;
    final by = h * .93, left = g.cupX - rimCx, top = by - cupH + g.dip, ry = g.rimLine;

    for (final f in g.fall) {
      if (f.past) _sweet(c, f.kind, f.x, f.y, f.a, f.p);
    }
    for (final b in g.bits) {
      c.save();
      c.translate(b.x, b.y);
      c.rotate(b.a);
      c.clipPath(
        Path()
          ..moveTo(0, 0)
          ..arcTo(Rect.fromCircle(center: Offset.zero, radius: sweetR), b.slice * pi / 3, pi / 3, false)
          ..close(),
      );
      _draw(c, Art.get(look.sprites[b.kind])!, Rect.fromCircle(center: Offset.zero, radius: sweetR), (1.1 - b.t) * 3);
      c.restore();
    }

    // contact shadow, then the cup's reflection in the varnish
    c.save();
    c.translate(left + baseX, by - 3);
    c.scale(1, .17);
    c.drawCircle(
      Offset.zero,
      82,
      Paint()..shader = ui.Gradient.radial(Offset.zero, 82, const [Color(0xDD000000), Color(0x88000000), Color(0x00000000)], const [0, .5, 1]),
    );
    c.restore();
    c.save();
    c.clipRect(Rect.fromLTWH(0, by - 3, worldW, h));
    c.translate(left, by * 2 - 5);
    c.scale(1, -1);
    _draw(c, cup, Rect.fromLTWH(0, by - cupH, cupW, cupH), .2);
    c.restore();

    c.save();
    if (!g.calm) {
      c.translate(g.cupX, by);
      c.rotate((g.cupV * .00011).clamp(-.09, .09));
      c.translate(-g.cupX, -by);
    }
    _draw(c, cup, Rect.fromLTWH(left, top, cupW, cupH));
    final rim = Offset(g.cupX, ry);
    if (g.wave > .03) {
      for (var i = 0; i < 2; i++) {
        final k = (1 - g.wave) * (1 - i * .35);
        c.drawOval(
          Rect.fromCenter(center: rim + const Offset(0, 5), width: rimX * 1.72 * k, height: rimYr * 1.36 * k),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = Color.fromRGBO(255, 240, 214, g.wave * .7),
        );
      }
    }
    // dunked sweets go behind the front lip
    if (g.dunks.isNotEmpty) {
      c.save();
      c.clipPath(
        Path()
          ..addRect(Rect.fromLTRB(-50, -50, worldW + 50, ry))
          ..addOval(Rect.fromCenter(center: rim, width: rimX * 1.9, height: rimYr * 1.8)),
      );
      for (final d in g.dunks) {
        _sweet(c, d.kind, g.cupX + d.dx * (1 - d.t * .55), ry - sweetR * .35 + d.t * d.t * sweetR * 2.1, d.a, 0, 1 - d.t * .45);
      }
      c.restore();
    }
    c.restore();

    for (final s in g.steam) {
      final r = 9 + s.t * 22, at = Offset(g.cupX + s.x + sin(s.s + s.t * 5) * 9, ry - 6 - s.t * 105);
      c.drawCircle(at, r, Paint()..shader = ui.Gradient.radial(at, r, [Color.fromRGBO(255, 248, 235, sin(s.t * pi) * .13), const Color(0x00FFF8EB)]));
    }
    for (final f in g.fall) {
      if (!f.past) _sweet(c, f.kind, f.x, f.y, f.a, f.p);
    }
    for (final d in g.drops) {
      final o = ((.75 - d.t) * 4).clamp(0.0, 1.0);
      c.drawCircle(Offset(d.x, d.y), d.r, Paint()..color = Color.fromRGBO(122, 69, 32, o));
      c.drawCircle(Offset(d.x - d.r * .3, d.y - d.r * .3), d.r * .35, Paint()..color = Color.fromRGBO(243, 207, 156, o));
    }
    for (final p in g.pops) {
      final o = ((.9 - p.t) * 3).clamp(0.0, 1.0);
      final t = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: p.text,
          style: TextStyle(
            fontFamily: display,
            fontSize: p.gold ? 38 : 28,
            color: (p.gold ? const Color(0xFFFFD98A) : milk).withValues(alpha: o),
            shadows: [Shadow(blurRadius: 8, color: Color.fromRGBO(0, 0, 0, .7 * o))],
          ),
        ),
      )..layout();
      t.paint(c, Offset(p.x - t.width / 2, p.y - 52 * (1 - pow(1 - p.t / .9, 3)) - t.height * .75));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_Painter o) => o.look != look || o.run != run;
}
