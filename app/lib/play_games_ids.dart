/// Play Games Services ids. Create them in Play Console > Play Games Services > Configuration,
/// paste them here and set `app_id` in android/app/src/main/res/values/games_ids.xml.
/// While [leaderboardBestScore] is empty the feature stays off and the game plays as before.
class PlayGamesIds {
  PlayGamesIds._();
  static const String leaderboardBestScore = 'CgkIiLy5z_MIEAIQAA';
  static bool get configured => leaderboardBestScore.isNotEmpty;
}
