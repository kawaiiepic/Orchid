import '../widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../models/addon.dart';
import '../services/downloads.dart';
import '../services/music_library.dart';
import '../services/player_service.dart';
import '../widgets/orchid_style.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../widgets/song_context_menu.dart';

/// Interleave sources so an artist with many results cannot crowd out a
/// shorter list. Use the full text identity for non-Latin titles.
List<TrackResult> blendTracks(List<List<TrackResult>> groups) {
  final seen = <(String, String)>{};
  final mix = <TrackResult>[];
  for (var i = 0; groups.any((g) => i < g.length) && mix.length < 25; i++) {
    for (final group in groups) {
      if (i >= group.length) continue;
      final t = group[i];
      if (seen
          .add((t.artist.trim().toLowerCase(), t.title.trim().toLowerCase()))) {
        mix.add(t);
      }
      if (mix.length == 25) break;
    }
  }
  return mix;
}

class MixBuilderScreen extends StatefulWidget {
  final MusicLibrary library;
  final PlayerService player;
  final List<InstalledAddon> addons;
  const MixBuilderScreen(
      {super.key,
      required this.library,
      required this.player,
      required this.addons});
  @override
  State<MixBuilderScreen> createState() => _MixBuilderScreenState();
}

class _MixBuilderScreenState extends State<MixBuilderScreen> {
  final _input = TextEditingController();
  List<TrackResult> _mix = [];
  String _title = '';
  String? _message;
  bool _busy = false, _saved = false;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _buildMix() async {
    if (_busy) return;
    final seeds = _input.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (seeds.isEmpty ||
        seeds.length > 3 ||
        seeds.any((s) => s.length < 2 || s.length > 60)) {
      setState(() => _message =
          'Enter one to three artists or genres, separated by commas.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _mix = [];
      _saved = false;
    });
    final service = widget.player.addonService;
    final groups = await Future.wait(seeds.map((term) async {
      try {
        final tracks = await service
            .search(widget.addons, term)
            .timeout(const Duration(seconds: 22));
        return [...tracks]..shuffle();
      } catch (_) {
        return <TrackResult>[];
      }
    }));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _title = seeds.join(' + ');
      _mix = blendTracks(groups);
      if (_mix.isEmpty) {
        _message =
            'No songs found. Check your connection or try another artist.';
      } else if (groups.any((g) => g.isEmpty)) {
        _message = 'Some searches returned no songs.';
      }
    });
  }

  Future<void> _save() async {
    if (_busy || _saved) return;
    setState(() => _busy = true);
    try {
      await widget.library
          .importPlaylist(_title, _mix.map(Downloads.songOf).toList());
      if (mounted) {
        setState(() {
          _saved = true;
          _message = 'Saved to Playlists.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Could not sync this mix. Check Playlists before retrying.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _play(TrackResult t) async {
    widget.player.setAddons(widget.addons);
    try {
      await widget.player.playTrack(t, fromQueue: _mix);
    } catch (_) {
      if (mounted) {
        setState(
            () => _message = widget.player.error ?? 'Playback unavailable.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = OrchidStyle.iosDockClearance(context);
    return ListView(
        padding:
            EdgeInsets.fromLTRB(20, 18, 20, bottom == 0 ? 120 : bottom + 22),
        children: [
          const Text('Mix Builder', style: OrchidStyle.heading),
          const SizedBox(height: 8),
          const Text(
                  'Blend up to three artists or genres. Separate them with commas.')
              .muted(),
          const SizedBox(height: 22),
          OrchidAdaptiveControls.input(context,
              controller: _input,
              enabled: !_busy,
              onSubmitted: (_) => _buildMix(),
              placeholder: 'Jazz, soul, bossa nova'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 10, children: [
            for (final label in [
              'Dream pop, indie',
              'Jazz, soul',
              'House, disco'
            ])
              OrchidAdaptiveControls.button(
                  onPressed: _busy
                      ? null
                      : () {
                          _input.text = label;
                          _buildMix();
                        },
                  child: Text(label)),
          ]),
          const SizedBox(height: 20),
          Align(
              alignment: Alignment.centerLeft,
              child: OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: _busy ? null : _buildMix,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_busy)
                      const OrchidLoadingIndicator()
                    else
                      const Icon(LucideIcons.shuffle, size: 17),
                    const SizedBox(width: 9),
                    Text(_busy ? 'Working…' : 'Build mix')
                  ]))),
          if (_message != null)
            Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_message!).muted()),
          if (_mix.isNotEmpty) ...[
            const SizedBox(height: 24),
            OrchidSectionHeader(
                title: _title, subtitle: '${_mix.length} songs'),
            Wrap(spacing: 10, runSpacing: 8, children: [
              OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: () => _play(_mix.first),
                  child: const Text('Play mix')),
              OrchidAdaptiveControls.button(
                  onPressed: _busy || _saved ? null : _save,
                  child: Text(_saved ? 'Saved' : 'Save playlist')),
            ]),
            const SizedBox(height: 14),
            for (final t in _mix)
              SongContextMenu(
                  track: t,
                  player: widget.player,
                  library: widget.library,
                  addons: widget.addons,
                  addonService: widget.player.addonService,
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _play(t),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Row(children: [
                            DownloadCover.track(
                                widget.player.addonService.downloads, t,
                                size: 48,
                                fallback: ClipRRect(
                                    borderRadius: BorderRadius.circular(7),
                                    child: SizedBox.square(
                                        dimension: 48,
                                        child: t.artworkUrl == null
                                            ? const Icon(LucideIcons.music2)
                                            : Image.network(t.artworkUrl!,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                        LucideIcons.music2))))),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(t.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis)
                                      .semiBold(),
                                  Text(t.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis)
                                      .muted()
                                ])),
                            DownloadStatus.track(
                                widget.player.addonService.downloads, t),
                            const SizedBox(width: 42),
                          ])))),
          ],
        ]);
  }
}
