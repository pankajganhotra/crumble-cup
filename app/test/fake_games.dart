import 'package:crumblecup/play_games.dart';

/// Stands in for Play Games with the ids filled in.
class GamesOffered extends PlayGames {
  GamesOffered([this.name = 'Asha']);
  final String name;
  bool _in = false;
  @override
  bool get available => true;
  @override
  bool get signedIn => _in;
  @override
  Future<void> signIn() async => _in = true;
  @override
  Future<String?> playerName() async => _in ? name : null;
  @override
  Future<void> submitScore(int score) async {}
  @override
  Future<void> showLeaderboard() async {}
}
