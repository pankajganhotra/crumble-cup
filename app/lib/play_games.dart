import 'package:flutter/foundation.dart';
import 'package:games_services/games_services.dart';

import 'play_games_ids.dart';

/// Google Play Games, offered and never required. Every call swallows failure so the game
/// plays the same offline and signed out. The name stays on the phone. Swap [instance] in tests.
abstract class PlayGames {
  static PlayGames instance = PlayGamesIds.configured && !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? _Live() : PlayGames.off();

  PlayGames();
  factory PlayGames.off() = _Off;

  /// False while the ids are empty: the UI shows nothing about Play Games.
  bool get available;
  bool get signedIn;
  /// Picks up a sign-in from an earlier launch, without asking.
  Future<void> refresh();
  Future<void> signIn();
  Future<String?> playerName();
  Future<void> submitScore(int score);
  Future<void> showLeaderboard();
}

class _Off extends PlayGames {
  @override
  bool get available => false;
  @override
  bool get signedIn => false;
  @override
  Future<void> refresh() async {}
  @override
  Future<void> signIn() async {}
  @override
  Future<String?> playerName() async => null;
  @override
  Future<void> submitScore(int score) async {}
  @override
  Future<void> showLeaderboard() async {}
}

class _Live extends PlayGames {
  bool _in = false;
  @override
  bool get available => true;
  @override
  bool get signedIn => _in;

  @override
  Future<void> refresh() async {
    try {
      _in = await GamesServices.isSignedIn;
    } catch (e) {
      debugPrint('Play Games check failed: $e');
    }
  }

  @override
  Future<void> signIn() async {
    try {
      await GamesServices.signIn();
      _in = await GamesServices.isSignedIn;
    } catch (e) {
      debugPrint('Play Games sign-in failed: $e');
      _in = false;
    }
  }

  @override
  Future<String?> playerName() async {
    if (!_in) return null;
    try {
      return await GamesServices.getPlayerName();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> submitScore(int score) async {
    if (!_in || score <= 0) return;
    try {
      await GamesServices.submitScore(score: Score(androidLeaderboardID: PlayGamesIds.leaderboardBestScore, value: score));
    } catch (e) {
      debugPrint('Play Games score failed: $e');
    }
  }

  @override
  Future<void> showLeaderboard() async {
    if (!_in) await signIn();
    if (!_in) return;
    try {
      await GamesServices.showLeaderboards(androidLeaderboardID: PlayGamesIds.leaderboardBestScore);
    } catch (e) {
      debugPrint('Play Games leaderboard failed: $e');
    }
  }
}
