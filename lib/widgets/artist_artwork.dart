import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'orchid_hover_zoom.dart';
import '../services/artist_image_service.dart';

/// Artist portraits are looked up by name, not inferred from an album cover.
class ArtistArtwork extends StatelessWidget {
  final String artist;
  final double size;
  final String? fallbackUrl;
  final double radius;
  final bool zoomOnHover;
  final Alignment alignment;

  const ArtistArtwork({
    super.key,
    required this.artist,
    required this.size,
    this.fallbackUrl,
    this.radius = 12,
    this.zoomOnHover = false,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: ArtistImageService.instance.imageFor(artist),
    builder: (context, snapshot) {
      final url = snapshot.data ?? fallbackUrl;
      final artwork = SizedBox(
        width: size,
        height: size,
        child: url == null || !url.startsWith('https://')
            ? _placeholder(context)
            : Image.network(
                url,
                fit: BoxFit.cover,
                alignment: alignment,
                errorBuilder: (_, __, ___) => _placeholder(context),
              ),
      );
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: zoomOnHover ? OrchidHoverZoom(child: artwork) : artwork,
      );
    },
  );

  Widget _placeholder(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFB4B4BA), Color(0xFF7C7C84)],
      ),
    ),
    child: Center(
      child: Icon(CupertinoIcons.music_mic,
          color: const Color(0xE6FFFFFF),
          size: (size * 0.38).clamp(0.0, 120.0)),
    ),
  );
}
