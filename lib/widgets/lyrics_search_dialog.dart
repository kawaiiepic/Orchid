import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

import 'orchid_style.dart';
import 'player_glass.dart';
import '../models/addon.dart';
import '../services/lyrics_service.dart';

class LyricsSearchDialog extends StatefulWidget {
  const LyricsSearchDialog(
      {super.key, required this.track, required this.service});

  final TrackResult track;
  final LyricsService service;

  @override
  State<LyricsSearchDialog> createState() => _LyricsSearchDialogState();
}

class _LyricsSearchDialogState extends State<LyricsSearchDialog> {
  late final TextEditingController _title;
  late final TextEditingController _artist;
  List<LyricsSearchMatch> _matches = const [];
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.track.title);
    _artist = TextEditingController(text: widget.track.artist);
    unawaited(_search());
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_busy) return;
    final title = _title.text.trim();
    final artist = _artist.text.trim();
    if (title.isEmpty) {
      setState(() => _message = 'Enter a song title to search.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _matches = const [];
    });
    try {
      final matches =
          await widget.service.searchLyrics(title: title, artist: artist);
      if (!mounted) return;
      setState(() {
        _matches = matches;
        _message = matches.isEmpty
            ? 'No lyrics found. Try changing the title or artist.'
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() =>
          _message = 'Lyrics search is temporarily unavailable. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OrchidArtworkTheme(
        child: Padding(
          padding: MediaQuery.viewInsetsOf(context) + const EdgeInsets.all(16),
          child: Center(
              child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: PlayerGlass(
              radius: 28,
              settings: const glass.LiquidGlassSettings(
                  glassColor: Color(0xE80E0D14), blur: 18, thickness: 20),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    const Expanded(
                        child: Text('Search lyrics',
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.6))),
                    GhostButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Close')),
                  ]),
                  const SizedBox(height: 12),
                  Flexible(
                      child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .5),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                              controller: _title,
                              placeholder: const Text('Song title')),
                          const SizedBox(height: 8),
                          TextField(
                              controller: _artist,
                              onSubmitted: (_) => _search(),
                              placeholder: const Text('Artist (optional)')),
                          const SizedBox(height: 8),
                          PrimaryButton(
                              onPressed: _busy ? null : _search,
                              child: const Text('Search LRCLIB')),
                          if (_busy || _message != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(_busy ? 'Searching…' : _message!)
                                  .muted(),
                            ),
                          for (final match in _matches)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: OutlineButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(match.lyrics),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(match.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis)
                                        .semiBold(),
                                    Text(
                                            [
                                              if (match.artist.isNotEmpty)
                                                match.artist,
                                              if (match.album.isNotEmpty)
                                                match.album,
                                              if (match.duration
                                                  case final seconds?)
                                                '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                                              match.lyrics.hasSync
                                                  ? 'Synced'
                                                  : 'Plain text',
                                            ].join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis)
                                        .small()
                                        .muted(),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )),
                ]),
              ),
            ),
          )),
        ),
      );
}
