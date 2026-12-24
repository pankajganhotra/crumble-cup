import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';

/// Coins paid out for a finished run.
int coinsFor(int score) => score ~/ 20;
const adCoins = 40;

class RunTotals {
  const RunTotals(this.score, this.caught, this.golds, this.bestCombo);
  final int score, caught, golds, bestCombo;
}

/// 3-16 letters, digits or spaces, trimmed and single-spaced; null when it is not a valid name.
String? cleanName(String raw) {
  final s = raw.trim().replaceAll(RegExp(r' +'), ' ');
  return RegExp(r'^[\p{L}\p{N} ]{3,16}$', unicode: true).hasMatch(s) ? s : null;
}

/// A Play Games name made to fit: odd characters dropped, cut to 16.
String? fromPlayGames(String? raw) {
  if (raw == null) return null;
  final s = raw.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '').trim().replaceAll(RegExp(r' +'), ' ');
  return cleanName(s.length > 16 ? s.substring(0, 16) : s);
}

const defaultName = 'Barista';

/// The player's profile, wallet and settings. Lives only on this phone.
class Save extends ChangeNotifier {
  Save(this._prefs) {
    try {
      final j = jsonDecode(_prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
      name = j['name'] as String? ?? name;
      avatar = avatars.contains(j['avatar']) ? j['avatar'] as String : avatar;
      coins = max(0, j['coins'] as int? ?? 0);
      best = j['best'] as int? ?? 0;
      runs = j['runs'] as int? ?? 0;
      caught = j['caught'] as int? ?? 0;
      golds = j['golds'] as int? ?? 0;
      bestCombo = j['bestCombo'] as int? ?? 0;
      sound = j['sound'] as bool? ?? true;
      vibration = j['vibration'] as bool? ?? true;
      _earned.addAll((j['earned'] as List? ?? const []).cast<String>());
      _paid.addAll((j['paid'] as List? ?? const []).cast<String>());
      (j['on'] as Map? ?? const {}).forEach((k, v) => _on['$k'] = '$v');
    } catch (e) {
      debugPrint('Save unreadable, starting fresh: $e'); // paid items come back from Google Play
    }
  }

  static const _key = 'save1';
  final SharedPreferences _prefs;

  String name = defaultName, avatar = avatars.first;
  int coins = 0, best = 0, runs = 0, caught = 0, golds = 0, bestCombo = 0;
  bool sound = true, vibration = true;
  final Set<String> _earned = {}, _paid = {};
  final Map<String, String> _on = {};

  Future<void> _store() {
    notifyListeners();
    return _prefs.setString(
      _key,
      jsonEncode({
        'name': name,
        'avatar': avatar,
        'coins': coins,
        'best': best,
        'runs': runs,
        'caught': caught,
        'golds': golds,
        'bestCombo': bestCombo,
        'sound': sound,
        'vibration': vibration,
        'earned': [..._earned],
        'paid': [..._paid],
        'on': _on,
      }),
    );
  }

  bool get adsRemoved => _paid.contains(removeAds);
  bool owns(Item i) => i.free || _earned.contains(i.id) || _paid.contains(i.sku);
  int get ownedCount => catalog.where(owns).length;

  /// Falls back to the default when a purchase was refunded.
  Item equipped(Kind k) {
    final i = byId[_on[k.name]];
    return i != null && i.kind == k && owns(i) ? i : defaultOf(k);
  }

  Future<void> equip(Item i) async {
    if (!owns(i)) return;
    _on[i.kind.name] = i.id;
    await _store();
  }

  /// False when it is not a coin item, is already owned, or costs too much.
  Future<bool> buyWithCoins(Item i) async {
    if (i.coins <= 0 || owns(i) || coins < i.coins) return false;
    coins -= i.coins;
    _earned.add(i.id);
    _on[i.kind.name] = i.id;
    await _store();
    return true;
  }

  Future<void> addCoins(int n) async {
    coins += n;
    await _store();
  }

  /// Books a run the moment it ends, so closing the app on the result screen loses nothing.
  /// After "one more life" the same run ends again: [already] holds what was booked the first time.
  Future<void> finishRun(RunTotals now, {RunTotals? already}) async {
    final was = already ?? const RunTotals(0, 0, 0, 0);
    if (already == null) runs++;
    coins += coinsFor(now.score) - coinsFor(was.score);
    caught += now.caught - was.caught;
    golds += now.golds - was.golds;
    best = max(best, now.score);
    bestCombo = max(bestCombo, now.bestCombo);
    await _store();
  }

  Future<void> grantPaid(String sku) async {
    if (skus.contains(sku) && _paid.add(sku)) await _store();
  }

  /// Google Play's own list wins: brings back lost purchases and drops refunded ones.
  Future<void> syncPaid(Set<String> fromPlay) async {
    final now = fromPlay.intersection(skus);
    if (setEquals(now, _paid)) return;
    _paid
      ..clear()
      ..addAll(now);
    await _store();
  }

  Future<void> setProfile({String? name, String? avatar}) async {
    final n = cleanName(name ?? '');
    if (n != null) this.name = n;
    if (avatars.contains(avatar)) this.avatar = avatar!;
    await _store();
  }

  /// Starts the name from Play Games, only while the player has not chosen one.
  Future<void> adoptPlayGamesName(String? raw) async {
    final n = fromPlayGames(raw);
    if (name == defaultName && n != null) await setProfile(name: n);
  }

  Future<void> setSwitches({bool? sound, bool? vibration}) async {
    this.sound = sound ?? this.sound;
    this.vibration = vibration ?? this.vibration;
    await _store();
  }

  /// Clears the profile, scores and coin items. Play purchases stay with the Google account.
  Future<void> reset() async {
    name = defaultName;
    avatar = avatars.first;
    coins = best = runs = caught = golds = bestCombo = 0;
    _earned.clear();
    _on.clear();
    await _store();
  }
}
