import 'package:cached_network_image/cached_network_image.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/downloads.dart';
import 'download_status.dart';

/// Every player surface checks local artwork before starting a network load.
/// The parent sets the dimensions so this can also fill the blurred backdrop.
class PlayerArtwork extends StatelessWidget {
  const PlayerArtwork(this.store, this.track, {super.key});

  final Downloads store;
  final TrackResult track;

  @override
  Widget build(BuildContext context) {
    final url = track.artworkUrl;
    return DownloadCover.track(store, track,
        size: double.infinity,
        radius: 0,
        fallback: url != null &&
                (url.startsWith('https://') || url.startsWith('http://'))
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => PlayerArtworkFallback(track))
            : PlayerArtworkFallback(track));
  }
}

/// A stable record sleeve for tracks with absent or unavailable artwork.
class PlayerArtworkFallback extends StatelessWidget {
  const PlayerArtworkFallback(this.track, {super.key});

  final TrackResult? track;

  static const _sleeves = [
    [Color(0xFFF58E81), Color(0xFFA5416E), Color(0xFF361C44)],
    [Color(0xFF6BD7D2), Color(0xFF30738D), Color(0xFF1C2142)],
    [Color(0xFFECB573), Color(0xFFBC534B), Color(0xFF422536)],
    [Color(0xFFABA8F9), Color(0xFF6155AC), Color(0xFF251C40)],
    [Color(0xFF78A8E5), Color(0xFF4F569E), Color(0xFF321D4F)],
  ];

  @override
  Widget build(BuildContext context) {
    final key = '${track?.artist}|${track?.album ?? track?.title}';
    final seed = key.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0xffff);
    final palette = _sleeves[seed % _sleeves.length];
    return ExcludeSemantics(
        child: DecoratedBox(
      decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: palette)),
      child: CustomPaint(
          painter: _RecordPainter(palette.first),
          child: const SizedBox.expand()),
    ));
  }
}

class _RecordPainter extends CustomPainter {
  const _RecordPainter(this.label);
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .37;
    final disc = Paint()
      ..shader = const SweepGradient(colors: [
        Color(0xFF161421),
        Color(0xFF51465C),
        Color(0xFF17151F),
        Color(0xFF161421),
        Color(0xFF51465C),
        Color(0xFF17151F),
        Color(0xFF161421),
      ]).createShader(Offset.zero & size);
    canvas.drawCircle(center, radius, disc);
    if (radius > 30) {
      final groove = Paint()
        ..color = const Color(0x20FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius / 210;
      for (var i = 8; i <= 19; i++) {
        canvas.drawCircle(center, radius * i / 20, groove);
      }
    }
    canvas.drawCircle(center, radius * .34, Paint()..color = label);
    canvas.drawCircle(
        center, radius * .06, Paint()..color = const Color(0xFF17151F));
  }

  @override
  bool shouldRepaint(_RecordPainter oldDelegate) => oldDelegate.label != label;
}
