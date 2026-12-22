import 'package:miniaudio_player/miniaudio_player.dart' as mini;

/// Local stereo DSP. Each mode configures both native decks, including the
/// next track during crossfade. These effects do not require a surround mix.
enum SpatialAudioMode {
  off('Off', 'Keep the original stereo image.'),
  headphones('Headphones',
      'Blend a little of each channel into the opposite ear for a speaker-like sound.'),
  wide('Wide', 'Widen the stereo image while keeping vocals centered.');

  const SpatialAudioMode(this.label, this.description);
  final String label;
  final String description;

  static SpatialAudioMode fromPreference(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ?? off;

  Future<void> apply(mini.MiniaudioEngine<String> engine) async {
    // Always clear the previous effect when switching directly between modes.
    await engine.action.setCrossfeed(this == headphones
        ? mini.CrossfeedMode.moffatBauer
        : mini.CrossfeedMode.off);
    await engine.action.setSpatializer(
      enabled: this == wide,
      width: this == wide ? 1.25 : 1.0,
    );
  }
}
