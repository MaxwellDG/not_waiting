import 'package:audioplayers/audioplayers.dart';

/// Plays short bundled voice samples. Abstracted so widget tests can fake it.
abstract class SamplePlayer {
  /// Starts playing the asset at [assetPath] (relative to assets/).
  Future<void> play(String assetPath);

  Future<void> stop();

  /// Fires when the current sample finishes on its own.
  Stream<void> get onComplete;

  Future<void> dispose();
}

class AudioplayersSamplePlayer implements SamplePlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> play(String assetPath) async {
    await _player.stop();
    await _player.play(AssetSource(assetPath));
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Stream<void> get onComplete => _player.onPlayerComplete;

  @override
  Future<void> dispose() => _player.dispose();
}
