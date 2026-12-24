import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Daily streak: a calendar day (the phone's own date) on which one round was
/// finished. Pure maths lives in [StreakState.record] so it is unit-tested.
@immutable
class StreakState {
  const StreakState({
    this.current = 0,
    this.longest = 0,
    this.lastDay,
    this.lastUtcMs,
    this.days = const [],
  });

  final int current;
  final int longest;

  /// Local calendar day (days since epoch) of the last credited round.
  final int? lastDay;

  /// Real moment of that round; a clock moved back can never credit a day.
  final int? lastUtcMs;

  /// Credited days, newest last, capped at 14.
  final List<int> days;

  static int dayOf(DateTime local) =>
      DateTime.utc(local.year, local.month, local.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// Streak to show today: a missed day shows 0 until the next round makes it 1.
  int shownCurrent(DateTime now) {
    final last = lastDay;
    if (last == null) return 0;
    return dayOf(now) - last > 1 ? 0 : current;
  }

  /// Credits [now] if it is a later calendar day than the last credited one.
  StreakState record(DateTime now) {
    final today = dayOf(now);
    final last = lastDay;
    final utc = now.toUtc().millisecondsSinceEpoch;
    if (last != null) {
      if (today <= last) return this; // same day, or clock/zone moved back
      if (utc <= (lastUtcMs ?? 0)) return this; // clock moved back
    }
    final next = (last != null && today - last == 1) ? current + 1 : 1;
    final kept = [...days, today];
    return StreakState(
      current: next,
      longest: next > longest ? next : longest,
      lastDay: today,
      lastUtcMs: utc,
      days: kept.length > 14 ? kept.sublist(kept.length - 14) : kept,
    );
  }

  /// The 7 days ending today, oldest first, true when a round was finished.
  List<bool> lastSeven(DateTime now) {
    final today = dayOf(now);
    return [for (var i = 6; i >= 0; i--) days.contains(today - i)];
  }

  /// Coins for crediting a new day: 10 a day of the streak, up to 70. Earned only, never sold.
  static int coinsFor(int day) => (day.clamp(1, 7)) * 10;
}

class StreakState {
  const StreakState({
    this.current = 0,
    this.longest = 0,
    this.lastDay,
    this.lastUtcMs,
    this.days = const [],
  });

  final int current;
  final int longest;

  /// Local calendar day (days since epoch) of the last credited round.
  final int? lastDay;

  /// Real moment of that round; a clock moved back can never credit a day.
  final int? lastUtcMs;

  /// Credited days, newest last, capped at 14.
  final List<int> days;

  static int dayOf(DateTime local) =>
      DateTime.utc(local.year, local.month, local.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// Streak to show today: a missed day shows 0 until the next round makes it 1.
  int shownCurrent(DateTime now) {
    final last = lastDay;
    if (last == null) return 0;
    return dayOf(now) - last > 1 ? 0 : current;
  }

  /// Credits [now] if it is a later calendar day than the last credited one.
  StreakState record(DateTime now) {
    final today = dayOf(now);
    final last = lastDay;
    final utc = now.toUtc().millisecondsSinceEpoch;
    if (last != null) {
      if (today <= last) return this; // same day, or clock/zone moved back
      if (utc <= (lastUtcMs ?? 0)) return this; // clock moved back
    }
    final next = (last != null && today - last == 1) ? current + 1 : 1;
    final kept = [...days, today];
    return StreakState(
      current: next,
      longest: next > longest ? next : longest,
      lastDay: today,
      lastUtcMs: utc,
      days: kept.length > 14 ? kept.sublist(kept.length - 14) : kept,
    );
  }

  /// The 7 days ending today, oldest first, true when a round was finished.
  List<bool> lastSeven(DateTime now) {
    final today = dayOf(now);
    return [for (var i = 6; i >= 0; i--) days.contains(today - i)];
  }

  /// Extra followers at the start of a run: a small, earned, unbuyable reward.
  int bonusFollowers(DateTime now) {
    final s = shownCurrent(now);
    return s >= 7 ? 2 : (s >= 3 ? 1 : 0);
  }

  /// Opening shield (the same one a continue gives) from a 14-day streak.
  bool openingShield(DateTime now) => shownCurrent(now) >= 14;
}

class Streak extends ChangeNotifier {
  static const _kCurrent = 'streak_current';
  static const _kLongest = 'streak_longest';
  static const _kLastDay = 'streak_last_day';
  static const _kLastUtc = 'streak_last_utc';
  static const _kDays = 'streak_days';

  StreakState state = const StreakState();
  SharedPreferences? _prefs;

  Future<void> load([SharedPreferences? prefs]) async {
    try {
      _prefs = prefs ?? await SharedPreferences.getInstance();
      final p = _prefs!;
      state = StreakState(
        current: p.getInt(_kCurrent) ?? 0,
        longest: p.getInt(_kLongest) ?? 0,
        lastDay: p.getInt(_kLastDay),
        lastUtcMs: p.getInt(_kLastUtc),
        days: [for (final d in p.getStringList(_kDays) ?? const <String>[]) ?int.tryParse(d)],
      );
      notifyListeners();
    } catch (_) {
      // storage unavailable: play on with an empty streak
    }
  }

  /// Call when a round is finished. Returns the coins earned (0 when today was already counted).
  int recordRound([DateTime? now]) {
    final next = state.record(now ?? DateTime.now());
    if (identical(next, state)) return 0;
    state = next;
    final p = _prefs;
    if (p != null) {
      p.setInt(_kCurrent, next.current);
      p.setInt(_kLongest, next.longest);
      p.setInt(_kLastDay, next.lastDay!);
      p.setInt(_kLastUtc, next.lastUtcMs!);
      p.setStringList(_kDays, [for (final d in next.days) '$d']);
    }
    notifyListeners();
    return StreakState.coinsFor(next.current);
  }
}
