import 'dart:math';

/// The whole game in plain Dart: no Flutter, so scoring and difficulty are unit-tested.
/// The world is 400 wide; height follows the screen.
const double worldW = 400, sweetR = 33, cupW = 176;

/// Cup sprites are 681x486 with the rim ellipse at 270,82 and radii 266x76.
const double cupK = cupW / 681, cupH = 486 * cupK, rimX = 266 * cupK, rimYr = 76 * cupK;
const double rimCx = 270 * cupK, rimCy = 82 * cupK, baseX = 275 * cupK;
const int goldKind = 5;

class Sweet {
  Sweet(this.kind, this.x, this.y, this.v, this.a, this.w, this.p);
  final int kind;
  double x, y;
  final double v, w;
  double a, p;
  bool past = false, gone = false;
  bool get gold => kind == goldKind;
}

class Dunk {
  Dunk(this.kind, this.dx, this.a);
  final int kind;
  final double dx, a;
  double t = 0;
}

class Bit {
  Bit(this.kind, this.slice, this.x, this.y, this.a, this.vx, this.vy, this.w);
  final int kind, slice;
  double x, y, a, vx, vy, w, t = 0;
}

class Drop {
  Drop(this.x, this.y, this.vx, this.vy, this.r);
  double x, y, vy, t = 0;
  final double vx, r;
}

class Pop {
  Pop(this.text, this.x, this.y, this.gold);
  final String text;
  final double y;
  final bool gold;
  double x, t = 0;
}

class Steam {
  Steam(this.x, this.s);
  final double x, s;
  double t = 0;
}

enum Ev { caught, gold, missed, over }

class Run {
  Run({Random? random, this.demo = false, this.calm = false, this.onEvent}) : _r = random ?? Random();
  final Random _r;

  /// Demo plays itself on the home screen and in the shop; it never scores a loss.
  final bool demo;
  final bool calm;
  void Function(Ev)? onEvent;

  double h = 800, t = 0, cupX = worldW / 2, cupTo = worldW / 2, cupV = 0, dip = 0, wave = 0;
  double _next = .5, _lastX = worldW / 2;
  int score = 0, combo = 0, bestCombo = 0, lives = 3, caught = 0, golds = 0;
  bool continued = false;
  bool get over => lives <= 0;
  int get mult => min(5, 1 + combo ~/ 8);

  final fall = <Sweet>[], dunks = <Dunk>[], bits = <Bit>[], drops = <Drop>[], pops = <Pop>[], steam = <Steam>[];

  double _rnd(double a, double b) => a + _r.nextDouble() * (b - a);
  double get rimLine => h * .93 - cupH + rimCy + dip;
  double get speed => 230 + 330 * (1 - exp(-t / 70));
  double get interval => .44 + .76 * exp(-t / 48);

  void moveTo(double x) => cupTo = x.clamp(cupW * .36, worldW - cupW * .36);

  /// One more life after a rewarded ad, once per run.
  bool resume() {
    if (!over || continued) return false;
    continued = true;
    lives = 1;
    fall.clear();
    _next = .8;
    return true;
  }

  void _spawn() {
    final reach = 70 + interval * 330;
    const lo = sweetR + 8, hi = worldW - sweetR - 8;
    var x = (_lastX + _rnd(-reach, reach)).clamp(lo, hi);
    if ((x - _lastX).abs() < 30) x = (x + (x < worldW / 2 ? 70 : -70)).clamp(lo, hi);
    _lastX = x;
    fall.add(
      Sweet(_r.nextDouble() < .08 ? goldKind : _r.nextInt(5), x, -sweetR * 1.5, speed * _rnd(.92, 1.08), _rnd(0, 2 * pi), _rnd(-2.2, 2.2), _rnd(0, 2 * pi)),
    );
  }

  void _catch(Sweet c) {
    combo++;
    bestCombo = max(bestCombo, combo);
    caught++;
    if (c.gold) golds++;
    final n = (c.gold ? 50 : 10) * mult;
    score += n;
    dunks.add(Dunk(c.kind, c.x - cupX, c.a));
    dip = 5;
    wave = 1;
    final y = rimLine + 4;
    for (var i = 0; i < (calm ? 4 : 14); i++) {
      drops.add(Drop(c.x + _rnd(-16, 16), y, _rnd(-95, 95), _rnd(-260, -110), _rnd(1.3, 3.6)));
    }
    if (!demo) pops.add(Pop('+$n', c.x.clamp(40, worldW - 40), y - 34, c.gold));
    onEvent?.call(c.gold ? Ev.gold : Ev.caught);
  }

  void _miss(Sweet c) {
    for (var i = 0; i < 6; i++) {
      bits.add(Bit(c.kind, i, c.x, h * .945, c.a, _rnd(-130, 130), _rnd(-190, -60), _rnd(-7, 7)));
    }
    onEvent?.call(Ev.missed);
    if (c.gold || demo) return; // gold is a bonus: missing it costs nothing
    combo = 0;
    lives--;
    if (over) onEvent?.call(Ev.over);
  }

  void step(double dt) {
    if (demo) {
      final next = fall.where((f) => !f.past).fold<Sweet?>(null, (a, f) => a == null || f.y > a.y ? f : a);
      if (next != null) cupTo += (next.x.clamp(cupW * .36, worldW - cupW * .36) - cupTo) * (1 - exp(-5 * dt));
    }
    final ox = cupX;
    cupX += (cupTo - cupX) * (1 - exp(-28 * dt));
    cupV += ((cupX - ox) / dt - cupV) * min(1, dt * 12);
    dip *= exp(-9 * dt);
    wave *= exp(-3.5 * dt);
    // splash and points travel with the cup
    for (final d in drops) {
      d.x += cupX - ox;
    }
    for (final p in pops) {
      p.x += cupX - ox;
    }
    if (!over) {
      t += demo ? 0 : dt;
      _next -= dt;
      if (_next <= 0) {
        _spawn();
        _next = interval;
      }
      final line = rimLine - sweetR * .35;
      for (final f in fall) {
        f.y += f.v * dt;
        f.a += f.w * dt;
        f.p += dt * 2.4;
        if (!f.past && f.y >= line) {
          if ((f.x - cupX).abs() < rimX + sweetR * .28) {
            f.gone = true;
            _catch(f);
          } else {
            f.past = true;
          }
        }
        if (!f.gone && f.y >= h * .945 - sweetR * .5) {
          f.gone = true;
          _miss(f);
          if (over) break;
        }
      }
      fall.removeWhere((f) => f.gone);
    }
    for (final d in dunks) {
      d.t += dt / .42;
    }
    dunks.removeWhere((d) => d.t >= 1);
    for (final d in drops) {
      d.t += dt;
      d.vy += 720 * dt;
      d.x += d.vx * dt;
      d.y += d.vy * dt;
    }
    drops.removeWhere((d) => d.t >= .75);
    for (final b in bits) {
      b.t += dt;
      b.vy += 700 * dt;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      b.a += b.w * dt;
      if (b.y > h * .955) {
        b.y = h * .955;
        b.vy *= -.3;
        b.vx *= .6;
        b.w *= .5;
      }
    }
    bits.removeWhere((b) => b.t >= 1.1);
    for (final p in pops) {
      p.t += dt;
    }
    pops.removeWhere((p) => p.t >= .9);
    if (!calm && steam.length < 7 && _r.nextDouble() < dt * 2.4) steam.add(Steam(_rnd(-.55, .55) * rimX, _rnd(0, 2 * pi)));
    for (final s in steam) {
      s.t += dt / 3;
    }
    steam.removeWhere((s) => s.t >= 1);
  }
}
