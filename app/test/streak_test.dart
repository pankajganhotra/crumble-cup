import 'package:flutter_test/flutter_test.dart';
import 'package:crumblecup/save.dart';
import 'package:crumblecup/streak.dart';

void main() {
  const s0 = StreakState();
  StreakState play(StreakState s, DateTime t) => s.record(t);

  test('first round starts a streak at 1', () {
    final s = play(s0, DateTime(2026, 3, 1, 10));
    expect(s.current, 1);
    expect(s.longest, 1);
  });

  test('two rounds on one day count once', () {
    final a = play(s0, DateTime(2026, 3, 1, 10));
    final b = play(a, DateTime(2026, 3, 1, 22));
    expect(b.current, 1);
    expect(b.days, hasLength(1));
  });

  test('midnight: 23:59 then 00:01 is the next day', () {
    final a = play(s0, DateTime(2026, 3, 1, 23, 59));
    final b = play(a, DateTime(2026, 3, 2, 0, 1));
    expect(b.current, 2);
  });

  test('a missed day starts again at 1, longest is kept', () {
    var s = play(s0, DateTime(2026, 3, 1, 9));
    s = play(s, DateTime(2026, 3, 2, 9));
    s = play(s, DateTime(2026, 3, 3, 9));
    expect(s.longest, 3);
    expect(s.shownCurrent(DateTime(2026, 3, 5, 8)), 0);
    s = play(s, DateTime(2026, 3, 5, 9));
    expect(s.current, 1);
    expect(s.longest, 3);
  });

  test('moving the clock back adds no days', () {
    var s = play(s0, DateTime(2026, 3, 10, 12));
    s = play(s, DateTime(2026, 3, 11, 12));
    final back = play(s, DateTime(2026, 3, 9, 12));
    expect(back.current, 2);
    expect(back.days, hasLength(2));
    // Back to the old day, then forward again: still only the real next day.
    final fwd = play(back, DateTime(2026, 3, 12, 12));
    expect(fwd.current, 3);
  });

  test('a time zone change that makes the clock earlier adds nothing', () {
    // 23:30 local in UTC+5:30, then the phone moves to UTC-5 where it is the
    // same instant (a few hours later by the clock but an earlier date).
    final a = play(s0, DateTime.utc(2026, 3, 2, 18, 0)); // pretend local = UTC
    final earlierDate = DateTime.utc(2026, 3, 1, 23, 59);
    expect(play(a, earlierDate).current, 1);
    // Same calendar date after the move: no extra day either.
    expect(play(a, DateTime.utc(2026, 3, 2, 20)).current, 1);
  });

  test('last seven days and the 14 day cap', () {
    var s = s0;
    for (var d = 1; d <= 20; d++) {
      s = play(s, DateTime(2026, 3, d, 12));
    }
    expect(s.days, hasLength(14));
    final week = s.lastSeven(DateTime(2026, 3, 20, 13));
    expect(week, everyElement(isTrue));
    expect(s.lastSeven(DateTime(2026, 3, 22, 13)).last, isFalse);
  });

  test('coins for a new day: 10 a streak day, up to 70, and none for the same day', () {
    expect([for (final d in [1, 2, 7, 12]) StreakState.coinsFor(d)], [10, 20, 70, 70]);
    final st = Streak();
    expect(st.recordRound(DateTime(2026, 3, 1, 9)), 10);
    expect(st.recordRound(DateTime(2026, 3, 1, 21)), 0);
    expect(st.recordRound(DateTime(2026, 3, 2, 9)), 20);
    expect(st.recordRound(DateTime(2026, 3, 1, 9)), 0); // clock moved back
  });

  group('player name', () {
    test('accepts 3-16 letters, digits, spaces', () {
      expect(cleanName('  Asha  K 7 '), 'Asha K 7');
      expect(cleanName('ab'), isNull);
      expect(cleanName('a' * 17), isNull);
      expect(cleanName('bad!name'), isNull);
    });
    test('Play Games name is cleaned to fit', () {
      expect(fromPlayGames('Raj_Kumar★99'), 'RajKumar99');
      expect(fromPlayGames('x'), isNull);
    });
  });
}
