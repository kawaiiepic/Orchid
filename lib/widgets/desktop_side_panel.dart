import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/music_library.dart';
import '../services/player_service.dart';
import 'karaoke_lyrics.dart';
import 'lyrics_search_dialog.dart';
import 'mobile_catalog_header.dart' show AlbumPaper;
import 'orchid_style.dart';
import 'queue_sheet.dart';

enum DesktopPanel { lyrics, queue }

/// Lyrics or the queue beside the page, opened from the player bar.
class DesktopSidePanel extends StatelessWidget {
  const DesktopSidePanel(
      {super.key,
      required this.panel,
      required this.player,
      required this.library,
      required this.addons,
      required this.onClose,
      required this.onExpand});

  final DesktopPanel panel;
  final PlayerService player;
  final MusicLibrary library;
  final List<InstalledAddon> addons;
  final VoidCallback onClose;
  final VoidCallback onExpand;

  static const width = 316.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
          color: OrchidStyle.isPaper(context)
              ? const Color(0xFFF6F6F6)
              : const Color(0xFF242427),
          border: Border(
              left: BorderSide(
                  color: scheme.foreground.withValues(alpha: .09),
                  width: .7))),
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) => switch (panel) {
          DesktopPanel.lyrics => AlbumPaper(
              artwork: player.current?.artworkUrl, child: _lyrics(context)),
          DesktopPanel.queue => Column(children: [
              _bar(context, 'Queue'),
              Expanded(
                  child: QueuePanelBody(
                      player: player, library: library, addons: addons)),
            ]),
        },
      ),
    );
  }

  Widget _bar(BuildContext context, String name) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        child: Row(children: [
          _button(context, CupertinoIcons.xmark, 'Close $name', onClose),
          const Spacer(),
          if (panel == DesktopPanel.lyrics)
            _button(
                context,
                CupertinoIcons.search,
                'Search lyrics',
                player.current == null
                    ? null
                    : () => searchLyrics(context, player)),
          _button(
              context,
              CupertinoIcons.arrow_up_left_arrow_down_right,
              'Open Now Playing',
              player.current == null ? null : onExpand),
        ]),
      );

  Widget _button(BuildContext context, IconData icon, String label,
          VoidCallback? action) =>
      Semantics(
          button: true,
          label: label,
          enabled: action != null,
          child: IconButton.ghost(
              onPressed: action,
              icon: Icon(icon,
                  size: 15, color: Theme.of(context).colorScheme.foreground)));

  Widget _lyrics(BuildContext context) => Column(children: [
        _bar(context, 'Lyrics'),
        Expanded(
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: KeyedSubtree(
                    key: ValueKey(player.lyricsGeneration),
                    child: KaraokeLyrics(
                        player: player.player,
                        lyrics: player.lyrics,
                        loading: player.lyricsLoading,
                        fontScale: 1.08)))),
      ]);
}
