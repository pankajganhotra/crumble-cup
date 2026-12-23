import 'dart:math';

import 'package:crumblecup/rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays for [seconds], with the cup under the lowest sweet, or parked at [park].
Run play(Run r, double seconds, {double? park}) {
  for (var t = 0.0; t < seconds && !r.over; t += 1 / 60) {
    final low = r.fall.where((f) => !f.past).fold<Sweet?>(null, (a, f) => a == null || f.y > a.y ? f : a);
    r.moveTo(park ?? low?.x ?? 200);
    r.step(1 / 60);
  }
  return r;
}

void drop(Run r, int kind) {
  r.fall
    ..clear()
    ..add(Sweet(kind, r.cupX, r.rimLine - sweetR * .35 - 1, 300, 0, 0, 0));
  r.step(1 / 60);
}

void main() {
  test('a sweet is 10, gold is 50, and every eighth catch in a row lifts the multiplier to at most 5', () {
    final r = Run(random: Random(1));
    drop(r, 0);
    expect(r.score, 10);
    for (var i = 0; i < 6; i++) {
      drop(r, 1);
    }
    expect((r.score, r.mult), (70, 1));
    drop(r, 2); // the eighth
    expect((r.score, r.mult), (90, 2));
    drop(r, goldKind);
    expect(r.score, 190);
    r.combo = 400;
    expect(r.mult, 5);
  });

  test('three misses end the run, a miss resets the streak, missed gold is free', () {
    final events = <Ev>[];
    final r = Run(random: Random(1), onEvent: events.add);
    void miss(int kind) {
      r.fall
        ..clear()
        ..add(Sweet(kind, r.cupX, r.h * .945 - sweetR * .5, 300, 0, 0, 0)..past = true);
      r.step(1 / 60);
    }

    r.combo = 9;
    miss(goldKind);
    expect((r.lives, r.combo), (3, 9));
    miss(0);
    expect((r.lives, r.combo), (2, 0));
    miss(0);
    miss(0);
    expect(r.over, isTrue);
    expect(events.last, Ev.over);
    final score = r.score;
    r.step(1 / 60);
    expect((r.lives, r.score), (0, score));
  });

  test('one more life works once', () {
    final r = play(Run(random: Random(2)), 60, park: -500);
    expect(r.over, isTrue);
    expect(r.resume(), isTrue);
    expect((r.lives, r.over, r.fall.length), (1, false, 0));
    play(r, 60, park: -500);
    expect(r.over, isTrue);
    expect(r.resume(), isFalse);
  });

  test('it gets faster and denser, and every drop stays reachable', () {
    final r = Run(random: Random(3));
    final v0 = r.speed, i0 = r.interval;
    play(r, 120);
    expect(r.speed, greaterThan(v0 + 200));
    expect(r.interval, lessThan(i0 - .5));
    expect(r.lives, 3, reason: 'a perfect player must never be dropped an impossible sweet');
    expect(r.score, greaterThan(3000));
  });

  test('the demo never ends', () {
    final r = Run(random: Random(4), demo: true);
    for (var i = 0; i < 60 * 120; i++) {
      r.step(1 / 60);
    }
    expect(r.over, isFalse);
  });
}
