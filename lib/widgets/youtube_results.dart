import 'package:cached_network_image/cached_network_image.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/youtube_link.dart';
import 'track_duration.dart';

/// Songs and videos found by YouTube search on the Orchid server.
abstract final class YouTubeResults {
  static List<TrackResult> parse(Map<String, dynamic> data) => [
        for (final row in data['videos'] is List ? data['videos'] as List : [])
          if (row is Map && YouTubeLink.validId('${row['id']}') != null)
            TrackResult(
              id: '${row['id']}',
              title: '${row['title'] ?? ''}',
              artist: _artist('${row['channel'] ?? ''}'),
              artworkUrl: row['image'] is String ? row['image'] as String : null,
              duration: row['duration'] is int ? row['duration'] as int : null,
              videoId: '${row['id']}',
              sourceId: 'youtube',
              sourceName: 'YouTube',
            ),
      ];

  /// "Artist - Topic" and "ArtistVEVO" are channels that YouTube and labels
  /// run for an artist.
  static String _artist(String channel) {
    final name = channel
        .replaceFirst(RegExp(r'\s+-\s+Topic$'), '')
        .replaceFirst(RegExp(r'VEVO$'), '')
        .trim();
    return name.isEmpty ? 'YouTube' : name;
  }
}

class YouTubeVideoTile extends StatelessWidget {
  const YouTubeVideoTile(this.video, {super.key, required this.onTap});

  final TrackResult video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final length = trackDurationLabel(video.duration);
    final image = video.artworkUrl;
    return Semantics(
      button: true,
      label: '${video.title}, ${video.artist}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 8, 40, 8),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 128,
                height: 72,
                child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(color: scheme.muted),
                  if (image != null)
                    CachedNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const SizedBox.expand()),
                  if (length != null)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: const Color(0xCC000000),
                            borderRadius: BorderRadius.circular(4)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          child: Text(length,
                              style: const TextStyle(
                                  color: Color(0xFFFFFFFF), fontSize: 11)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 3),
                    Text(video.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13, color: scheme.mutedForeground)),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }
}
