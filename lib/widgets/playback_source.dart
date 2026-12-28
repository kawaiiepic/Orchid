import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/player_service.dart';

/// The logo of a music service. Its name is kept for screen readers and
/// shows on hover. An add-on without a known logo gets its first letter.
class SourceIcon extends StatelessWidget {
  const SourceIcon(this.name, {super.key, this.size = 14, this.color});

  final String name;
  final double size;

  /// Overrides the service's own colour, for use over artwork.
  final Color? color;

  static (IconData, Color?)? logo(String name) {
    final key = name.toLowerCase();
    if (key.contains('youtube')) {
      return (BootstrapIcons.youtube, const Color(0xFFFF0033));
    }
    if (key.contains('spotify')) {
      return (BootstrapIcons.spotify, const Color(0xFF1DB954));
    }
    if (key.contains('apple music') || key.contains('itunes')) {
      return (BootstrapIcons.apple, null);
    }
    if (key == 'downloaded') return (LucideIcons.circleArrowDown, null);
    if (key == 'library') return (LucideIcons.library, null);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final known = logo(name);
    final tint = color ??
        known?.$2 ?? Theme.of(context).colorScheme.mutedForeground;
    return Tooltip(
      tooltip: (_) => TooltipContainer(child: Text(name)),
      child: Semantics(
        label: 'From $name',
        excludeSemantics: true,
        child: known != null
            ? Icon(known.$1, size: size, color: tint)
            : Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: tint, width: 1)),
                child: Text(
                    name.trim().characters.firstOrNull?.toUpperCase() ?? '?',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        color: tint,
                        fontSize: size * .58,
                        height: 1,
                        fontWeight: FontWeight.w700)),
              ),
      ),
    );
  }
}

/// Which service the song is playing from, and in what quality.
class PlaybackSource extends StatelessWidget {
  const PlaybackSource(this.player, {super.key});

  final PlayerService player;

  /// Always over the darkened artwork, whatever the app theme.
  static const _color = Color(0xCCFFFFFF);

  /// The service to show a logo for, or null before a song has loaded.
  static String? nameOf(PlayerService player) {
    final name = player.current == null ? null : player.playingVia?.trim();
    return name?.isNotEmpty == true ? name : null;
  }

  @override
  Widget build(BuildContext context) {
    final name = nameOf(player);
    final quality = player.current == null ? null : player.qualityLabel;
    if (name == null && quality == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (name != null) SourceIcon(name, size: 15, color: _color),
        if (name != null && quality != null) const SizedBox(width: 6),
        if (quality != null)
          Flexible(
              child: Text(quality,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _color, fontSize: 13))),
      ]),
    );
  }
}
