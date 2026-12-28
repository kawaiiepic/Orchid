import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'browse_spotlight.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/music_library.dart';
import '../services/downloads.dart';
import 'orchid_style.dart';

/// A shared visual identity for empty playlists and missing artwork.
class PlaylistArtwork extends StatelessWidget {
  final List<SavedSong> songs;
  final bool favorite;
  final bool shared;
  final bool track;
  final Downloads? downloads;
  const PlaylistArtwork(this.songs,
      {super.key,
      this.downloads,
      this.favorite = false,
      this.shared = false,
      this.track = false});

  @override
  Widget build(BuildContext context) {
    final store = downloads;
    return store == null
        ? _art(context)
        : ListenableBuilder(
            listenable: store, builder: (context, _) => _art(context));
  }

  Widget _art(BuildContext context) {
    final unique = <String, SavedSong>{};
    if (!favorite) {
      for (final song in songs) {
        final url = song.artwork;
        if (url != null &&
            (url.startsWith('https://') || url.startsWith('http://'))) {
          unique.putIfAbsent(url, () => song);
        } else if (downloads?.artworkFor(song) != null) {
          unique[song.key] = song;
        }
        if (unique.length == 4) break;
      }
    }
    final covers = unique.values.toList();
    final accent = OrchidStyle.isPaper(context)
        ? OrchidStyle.libraryAccent
        : OrchidStyle.accent;
    final shade = HSLColor.fromColor(accent);
    final offset = songs.isEmpty
        ? 0
        : songs.first.artist.runes.fold<int>(0, (sum, rune) => sum + rune) % 58;
    final hue = (shade.hue + offset - 24) % 360;
    Widget fallback() {
      if (track && songs.isNotEmpty) {
        final song = songs.first;
        return sleeveFallback(song.artist, song.title, song.album);
      }
      if (favorite) {
        return ColoredBox(
            color: OrchidStyle.isPaper(context)
                ? const Color(0xFFEBEBED)
                : const Color(0xFF3A3A3D),
            child: LayoutBuilder(
                builder: (_, bounds) => Center(
                    child: Icon(CupertinoIcons.star_fill,
                        size: (bounds.biggest.shortestSide * .62)
                            .clamp(12.0, 190.0),
                        color: OrchidStyle.favorite))));
      }
      return DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: shared
              ? const [Color(0xff7aa1ff), Color(0xff7050ee), Color(0xff5120a0)]
              : [
                  HSLColor.fromAHSL(1, hue, .62, .63).toColor(),
                  HSLColor.fromAHSL(1, (hue + 33) % 360, .60, .32).toColor()
                ],
        )),
        child: LayoutBuilder(
            builder: (_, bounds) => Center(
                    child: Icon(
                  shared
                      ? CupertinoIcons.person_2_fill
                      : track
                          ? LucideIcons.music2
                          : LucideIcons.listMusic,
                  size: (bounds.biggest.shortestSide * .41).clamp(14.0, 80.0),
                  color: const Color(0xFFFFFFFF),
                ))),
      );
    }

    Widget cover(SavedSong song) {
      final file = downloads?.artworkFor(song);
      if (file != null) {
        return Image.file(file,
            fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback());
      }
      return Image.network(song.artwork!,
          fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback());
    }

    if (favorite || covers.isEmpty) return fallback();
    if (covers.length == 1) return cover(covers.first);
    // With three covers the first spans the whole left half, avoiding an
    // empty fourth tile. Each image fills its cell without distortion.
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final column in (covers.length == 3
          ? [
              [covers.first],
              covers.skip(1)
            ]
          : [covers.take(covers.length ~/ 2), covers.skip(covers.length ~/ 2)]))
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              for (final song in column) Expanded(child: cover(song)),
            ])),
    ]);
  }
}

class PlaylistThumbnail extends StatelessWidget {
  final SavedSong song;
  final double size;
  final Downloads? downloads;
  const PlaylistThumbnail(this.song,
      {super.key, this.size = 40, this.downloads});
  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: size,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: PlaylistArtwork([song], track: true, downloads: downloads)));
}
