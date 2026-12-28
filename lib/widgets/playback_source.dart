import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/player_service.dart';

/// Which service the song is playing from, and in what quality.
class PlaybackSource extends StatelessWidget {
  const PlaybackSource(this.player, {super.key});

  final PlayerService player;

  /// Always over the darkened artwork, whatever the app theme.
  static const _color = Color(0xCCFFFFFF);

  static String? label(PlayerService player) {
    if (player.current == null) return null;
    final source = player.playingVia?.trim();
    final quality = player.qualityLabel;
    return [
      if (source?.isNotEmpty == true) source!,
      if (quality != null &&
          !(quality == 'Preview' &&
              source?.toLowerCase().contains('preview') == true))
        quality,
    ].join(' · ').nullIfEmpty;
  }

  static IconData icon(String? source) {
    final name = source?.toLowerCase() ?? '';
    if (name.contains('youtube')) return LucideIcons.youtube;
    if (name == 'downloaded') return LucideIcons.circleArrowDown;
    return LucideIcons.audioLines;
  }

  @override
  Widget build(BuildContext context) {
    final text = label(player);
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        label: 'Playing from $text',
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon(player.playingVia),
              size: 14, color: _color),
          const SizedBox(width: 5),
          Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _color, fontSize: 13))),
        ]),
      ),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
