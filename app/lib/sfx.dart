import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'save.dart';

/// Short sounds made for this game (tool/sounds.py), plus vibration.
class Sfx {
  Sfx(this._save);
  final Save _save;
  final _pools = <String, AudioPool>{};

  Future<void> load() async {
    try {
      // Play alongside the player's own music instead of stopping it.
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.game,
            contentType: AndroidContentType.sonification,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      for (final n in [for (var i = 0; i <= 12; i++) 'plop$i', 'gold', 'crunch', 'coin']) {
        _pools[n] = await AudioPool.createFromAsset(path: 'sfx/$n.wav', maxPlayers: 2);
      }
    } catch (e) {
      debugPrint('Sound unavailable: $e');
    }
  }

  void _play(String n, [double v = 1]) {
    if (!_save.sound) return;
    _pools[n]?.start(volume: v).then<void>((_) {}, onError: (Object e) => debugPrint('Sound failed: $e'));
  }

  void _buzz(Future<void> Function() f) {
    if (_save.vibration) f();
  }

  void caught(int combo) {
    _play('plop${combo.clamp(0, 12)}');
    _buzz(HapticFeedback.lightImpact);
  }

  void gold() {
    _play('gold', .8);
    _buzz(HapticFeedback.mediumImpact);
  }

  void missed() {
    _play('crunch');
    _buzz(HapticFeedback.heavyImpact);
  }

  void coin() => _play('coin', .8);
}
