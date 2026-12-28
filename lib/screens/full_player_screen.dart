import 'dart:async';

import '../widgets/grouped.dart';
import '../widgets/player_glass.dart';
import '../widgets/video_cover.dart';
import '../services/song_videos.dart';
import '../widgets/playback_source.dart';
import 'youtube_screen.dart';
import '../widgets/download_status.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:orchid/widgets/karaoke_lyrics.dart';
import 'package:orchid/widgets/player_dismiss_gestures.dart';
import 'package:orchid/widgets/liquid_artwork_background.dart';
import 'package:orchid/widgets/queue_sheet.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/player_service.dart';
import '../services/music_library.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/orchid_style.dart';
import '../widgets/player_artwork_fallback.dart';
import '../services/animated_artwork_service.dart';
import '../widgets/canvas_video.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/audio_connect_sheet.dart';
import '../widgets/lyrics_search_dialog.dart';

class FullPlayerScreen extends StatefulWidget {
  final PlayerService player;
  final MusicLibrary? library;

  const FullPlayerScreen({super.key, required this.player, this.library});

  @override
  State<StatefulWidget> createState() => _FullPlayerScreen();
}

class _FullPlayerScreen extends State<FullPlayerScreen> {
  bool _desktopLyrics = true;
  bool _desktopQueue = false;
  bool _mobileLyrics = false;
  bool _mobileQueue = false;
  bool get _showingPanel => _mobileLyrics || _mobileQueue;
  bool _mobileControlsHidden = false;
  bool _animatedEnabled = true;
  final _failedArtwork = <String>{};
  bool _preferenceReady = false;
  OverlayEntry? _optionsOverlay;
  AnimatedArtwork? _appleArtwork;
  String? _artworkTrackKey;
  int _artworkRequest = 0;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_onTrackChanged);
    widget.player.addListener(_findVideo);
    _findVideo();
    _restoreArtworkPreference();
  }

  /// The YouTube video shown as the current song's cover.
  String? _video;
  String? _videoKey;

  /// Look up the song's video when the song or what it plays from changes.
  Future<void> _findVideo({bool again = false}) async {
    final player = widget.player;
    final track = player.current;
    final key = track == null ? '' : '${track.sourceId}|${track.id}|'
        '${player.videoIdFor(track)}';
    if (!VideoCover.supported || (key == _videoKey && !again)) return;
    final sameSong = !again && _videoKey != null && track != null &&
        _videoKey!.startsWith('${track.sourceId}|${track.id}|');
    _videoKey = key;
    if (_video != null && !sameSong) setState(() => _video = null);
    await SongVideos.instance.load();
    if (!mounted || _videoKey != key) return;
    final id = track == null || !SongVideos.instance.enabled ||
            !player.addonService.online
        ? null
        : await SongVideos.instance.find(track, player);
    if (mounted && _videoKey == key && id != _video) {
      setState(() => _video = id);
    }
  }

  /// Swap the cover for the song's video and back. With no known video, a
  /// YouTube search opens to choose one.
  Future<void> _toggleVideo() async {
    final track = widget.player.current;
    if (track == null) return;
    if (!VideoCover.supported) return openYouTube(context, widget.player, track);
    await SongVideos.instance.setEnabled(_video == null);
    await _findVideo(again: true);
    if (!mounted || !SongVideos.instance.enabled || _video != null ||
        !identical(widget.player.current, track)) {
      return;
    }
    await openYouTube(context, widget.player, track);
    if (mounted) await _findVideo(again: true);
  }

  void _videoFailed(String id) {
    SongVideos.instance.reportFailure(id);
    if (!mounted || _video != id) return;
    setState(() => _video = null);
    showToast(context: context, location: ToastLocation.topCenter,
        builder: (context, overlay) => const Card(
            padding: EdgeInsets.all(14),
            child: Text('YouTube can’t play this video as a cover. '
                'Tap the video button to choose another.')));
  }

  Widget _mainCover(TrackResult? track, {bool efficient = false}) {
    final id = _video;
    return id == null
        ? _cover(track, efficient: efficient)
        : VideoCover(
            key: ValueKey(id),
            videoId: id,
            player: widget.player.player,
            fallback: _stillArtwork(track),
            onFailure: () => _videoFailed(id),
          );
  }

  void _onTrackChanged() {
    if (!_preferenceReady || !_animatedEnabled) return;
    final track = widget.player.current;
    final key =
        '${widget.player.addonService.online}|${track?.artist ?? ''}|${track?.album ?? ''}|${track?.title ?? ''}';
    if (key == _artworkTrackKey) return;
    _artworkTrackKey = key;
    final request = ++_artworkRequest;
    final canSearch = track != null && widget.player.addonService.online &&
        track.artist.trim().isNotEmpty &&
        track.title.trim().isNotEmpty;
    setState(() {
      _appleArtwork = null;
      _failedArtwork.clear();
    });
    if (!canSearch) return;
    AnimatedArtworkService.instance
        .fetch(
      artist: track.artist,
      album: track.album,
      title: track.title,
    )
        .then((artwork) {
      if (!mounted || request != _artworkRequest) return;
      setState(() {
        _appleArtwork = artwork;
      });
    });
  }

  @override
  void dispose() {
    ++_artworkRequest;
    _closeOptions();
    widget.player.removeListener(_onTrackChanged);
    widget.player.removeListener(_findVideo);
    super.dispose();
  }

  Future<void> _restoreArtworkPreference() async {
    final enabled = await ArtworkPreference.read();
    if (!mounted || _preferenceReady) return;
    _preferenceReady = true;
    setState(() => _animatedEnabled = enabled);
    _onTrackChanged();
  }

  Future<void> _setAnimatedEnabled(bool enabled) async {
    setState(() {
      _preferenceReady = true;
      _animatedEnabled = enabled;
      _artworkTrackKey = null;
      _appleArtwork = null;
      ++_artworkRequest;
    });
    _closeOptions();
    _onTrackChanged();
    await ArtworkPreference.write(enabled);
  }

  void _closeOptions() {
    _optionsOverlay?.remove();
    _optionsOverlay?.dispose();
    _optionsOverlay = null;
  }

  void _showOptions() {
    _closeOptions();
    final top = MediaQuery.paddingOf(context).top + 54;
    _optionsOverlay = OverlayEntry(
      builder: (_) => Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _closeOptions,
          ),
        ),
        Positioned(
          top: top,
          right: 12,
          child: MenuSurface(
            child: SizedBox(
              width: 252,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setAnimatedEnabled(!_animatedEnabled),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 15, vertical: 12),
                    child: Row(children: [
                      Icon(
                          _animatedEnabled
                              ? LucideIcons.check
                              : LucideIcons.image,
                          size: 18),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(_animatedEnabled
                                  ? 'Disable animated artwork'
                                  : 'Enable animated artwork')
                              .small()),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
    Overlay.of(context).insert(_optionsOverlay!);
  }

  Widget _cover(TrackResult? track, {bool cinema = false, bool efficient = false}) {
    final url = _appleArtwork?.select(cinema: cinema, failed: _failedArtwork);
    if (!_animatedEnabled || url == null) return _stillArtwork(track);
    final request = _artworkRequest;
    return CanvasVideo(
      key: ValueKey(url),
      url: url,
      efficient: efficient,
      fallback: _stillArtwork(track),
      onFailure: () {
        if (mounted && request == _artworkRequest) {
          setState(() => _failedArtwork.add(url));
        }
      },
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    if (h > 0) return '$h:${m.padLeft(2, '0')}:$s';
    return '$m:$s';
  }

  Future<void> _findLyrics() => searchLyrics(context, widget.player);

  Widget _inlineLyrics() => Column(children: [
    Expanded(child: _lyricsBody(showSearch: false, fontScale: 1.1)),
    Align(alignment: Alignment.centerLeft, child: Semantics(
      button: true, label: 'Search lyrics',
      child: glass.GlassButton(
        width: 44, height: 44, shape: const glass.LiquidOval(),
        useOwnLayer: true, quality: glass.GlassQuality.premium,
        settings: OrchidStyle.musicGlassSettings,
        icon: const Icon(CupertinoIcons.search, size: 19, color: OrchidStyle.musicText),
        enabled: widget.player.current != null, onTap: _findLyrics,
      ),
    )),
  ]);

  Widget _lyricsBody({bool showSearch = true, double fontScale = 1}) {
    return Column(
      children: [
        if (showSearch)
          Align(
            alignment: Alignment.centerRight,
            child: PlayerGlass(child: GhostButton(
              onPressed: widget.player.current == null ? null : _findLyrics,
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.search, size: 16),
                SizedBox(width: 8),
                Text('Search lyrics', style: TextStyle(fontSize: 14)),
              ]),
            )),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(widget.player.lyricsGeneration),
              child: KaraokeLyrics(
                player: widget.player.player,
                lyrics: widget.player.lyrics,
                loading: widget.player.lyricsLoading,
                fontScale: fontScale,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _mobileNowPlaying(BuildContext context) {
    final track = widget.player.current;
    const foreground = Color(0xFFF9F5F8);
    const secondary = Color(0xD9F0E7EE);
    // SafeArea clears this for its children.
    final inset = MediaQuery.viewPaddingOf(context).top;
    return Scaffold(
      child: ClipRRect(
        borderRadius: BorderRadius.zero,
        child: Stack(fit: StackFit.expand, children: [
          // Keep a still background available when the video texture drops
          // a frame, loops, or is temporarily recreated.
          RepaintBoundary(
            child: LiquidArtworkBackground(
              artwork: track == null ? null : _stillArtwork(track),
              intensity: 0.95,
              child: const SizedBox.expand(),
            ),
          ),
          if (_mobileControlsHidden)
            Positioned.fill(
              child: IgnorePointer(
                  child: FractionallySizedBox(
            alignment: Alignment.topCenter,
            heightFactor: .66,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x00FFFFFF)
                ],
                stops: [0, .76, 1],
              ).createShader(bounds),
              child: ClipRect(child: _cover(track, cinema: true, efficient: true)),
            ),
          ))),
          // Only cinema mode has full-bleed video behind the text.
          if (_mobileControlsHidden)
            Positioned.fill(
              child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF130D16).withValues(alpha: .33),
                  const Color(0xFF140A14).withValues(alpha: .45),
                  const Color(0xFF080609).withValues(alpha: .76),
                ],
                stops: const [0.0, .52, 1.0],
              )),
            ),
          )),
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position:
                      Tween(begin: const Offset(0, .025), end: Offset.zero)
                          .animate(animation),
                  child: child,
                ),
              ),
              child: _mobileControlsHidden
                  ? GestureDetector(
                      key: const ValueKey('clean-player'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _mobileControlsHidden = false),
                      child: Stack(children: [
                        const SizedBox.expand(),
                        // Give synced karaoke lyrics the full available canvas while
                        // reserving the bottom strip for song and artist details.
                        if (_mobileLyrics)
                          Positioned.fill(
                            left: 18,
                            right: 18,
                            top: 12,
                            bottom: 120,
                            child: SafeArea(
                              bottom: false,
                              child: IgnorePointer(
                                child: RepaintBoundary(
                                    child: _lyricsBody(showSearch: false)),
                              ),
                            ),
                          ),
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 14,
                          child: SafeArea(
                            top: false,
                            child: IgnorePointer(
                              child: _mobileCinemaTrackInfo(track),
                            ),
                          ),
                        ),
                      ]),
                    )
                  : SafeArea(
                      key: const ValueKey('normal-player'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () =>
                            setState(() => _mobileControlsHidden = true),
                        child: LayoutBuilder(builder: (context, constraints) {
                          final compact = constraints.maxHeight < 690;
                          // The album, lyrics and queue share a single stage. Its
                          // height never depends on the selected view, so the
                          // scrubber and transport stay under the user's fingers.
                          final stageHeight = (constraints.maxHeight - (compact ? 326 : 352))
                              .clamp(210.0, (constraints.maxWidth + 58).clamp(210.0, 630.0));
                          // The cover runs edge to edge behind the status bar
                          // and melts into the background under the title.
                          return Stack(clipBehavior: Clip.none, children: [
                            if (!_showingPanel) Positioned(
                              top: -inset, left: 0, right: 0,
                              height: inset + 44 + stageHeight - (compact ? 34 : 26),
                              child: _bleedCover(track),
                            ),
                            SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(compact ? 18 : 23, 0, compact ? 18 : 23, 20),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  minHeight: (constraints.maxHeight - 20)
                                      .clamp(0.0, double.infinity)),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Center(
                                      child: Semantics(
                                    label: 'Minimize player',
                                    button: true,
                                    child: GestureDetector(
                                      onTap: _minimize,
                                      behavior: HitTestBehavior.opaque,
                                      child: SizedBox(
                                          width: 90,
                                          height: 44,
                                          child: Align(
                                            alignment: const Alignment(0, -.6),
                                            child: Container(
                                              width: 40,
                                              height: 5,
                                              decoration: BoxDecoration(
                                                color: const Color(0xAAFFFFFF),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                            ),
                                          )),
                                    ),
                                  )),
                                  SizedBox(height: stageHeight, child: Column(children: [
                                  if (!_showingPanel) ...[
                                    const Spacer(),
                                  ],
                                  Row(children: [
                                    if (_showingPanel) ...[
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: SizedBox.square(dimension: 56, child: _cover(track, efficient: true)),
                                      ),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                        child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(track?.title ?? 'No track playing',
                                            maxLines: _showingPanel ? 1 : 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: foreground,
                                                fontSize: _showingPanel ? 17 : compact ? 20 : 23,
                                                letterSpacing: -.45,
                                                height: 1.1,
                                                fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 3),
                                        Text(track?.artist ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: secondary,
                                                fontSize: _showingPanel ? 14 : compact ? 16 : 18)),
                                      ],
                                    )),
                                    if(track!=null) DownloadStatus.track(widget.player.addonService.downloads,track),
                                    if (track != null &&
                                        widget.library != null) ...[
                                      ListenableBuilder(
                                        listenable: widget.library!,
                                        builder: (context, _) {
                                          final saved = SavedSong(
                                              track.title, track.artist,
                                              album: track.album,
                                              artwork: track.artworkUrl,
                                              duration: track.duration);
                                          final liked =
                                              widget.library!.isFavorite(saved);
                                          return GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => widget.library!
                                                .toggleFavorite(saved),
                                            child: SizedBox(
                                              width: 46,
                                              height: 50,
                                              child: Center(child: _mobileBadge(
                                                liked ? CupertinoIcons.star_fill : CupertinoIcons.star,
                                              )),
                                            ),
                                          );
                                        },
                                      ),
                                      SongContextMenu(
                                        track: track,
                                        player: widget.player,
                                        library: widget.library!,
                                        openOnTap: true,
                                        showMenuButton: false,
                                        child: SizedBox(
                                          width: 44,
                                          height: 50,
                                          child: Center(child: _mobileBadge(CupertinoIcons.ellipsis)),
                                        ),
                                      ),
                                    ] else
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: _showOptions,
                                        child: const SizedBox(
                                            width: 44,
                                            height: 50,
                                            child: Icon(LucideIcons.ellipsis,
                                                size: 27, color: secondary)),
                                      ),
                                  ]),
                                  if (_showingPanel) ...[
                                    const SizedBox(height: 12),
                                    Expanded(child: _mobileQueue
                                      ? MobilePlaybackQueue(player: widget.player)
                                      : _inlineLyrics()),
                                  ],
                                  ])),
                                  _playbackFailure(),
                                  SizedBox(height: compact ? 6 : 10),
                                  _mobileProgress(),
                                  SizedBox(height: compact ? 16 : 24),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      _mobileTransport(
                                          CupertinoIcons.backward_fill,
                                          () => widget.player.playPrevious(),
                                          37, 'Previous track'),
                                      if (widget.player.playbackLoading)
                                        const SizedBox.square(
                                            dimension: 58,
                                            child: Center(
                                                child:
                                                    OrchidLoadingIndicator()))
                                      else
                                        _mobileTransport(
                                            widget.player.player.playing
                                                ? CupertinoIcons.pause_fill
                                                : CupertinoIcons.play_fill,
                                            widget.player.togglePlayPause,
                                            50, widget.player.player.playing ? 'Pause' : 'Play', primary: true),
                                      _mobileTransport(
                                          CupertinoIcons.forward_fill,
                                          widget.player.hasNext
                                              ? () => widget.player.playNext()
                                              : null,
                                          37, 'Next track'),
                                    ],
                                  ),
                                  SizedBox(height: compact ? 17 : 26),
                                  _mobileVolume(),
                                  const SizedBox(height: 9),
                                  _playerActions(),
                                ],
                              ),
                            ),
                          )]);
                        }),
                      ),
                    ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _mobileBadge(IconData icon) => Icon(icon, size: 25,
    color: const Color(0xFFF9F5F8));

  Widget _bleedCover(TrackResult? track) => ShaderMask(
    key: const ValueKey('mobile-cover'),
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
      stops: [0, .66, 1],
    ).createShader(bounds),
    child: ClipRect(child: _mainCover(track, efficient: true)),
  );

  /// Compact track information while the animated artwork is unobstructed.
  Widget _mobileCinemaTrackInfo(TrackResult? track) {
    const white = Color(0xFFF9F4FC);
    const faint = Color(0xDDE0D9E6);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.square(
          dimension: 58,
          child: _stillArtwork(track),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(track?.title ?? 'No track playing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: white,
                    shadows: [Shadow(color: Color(0xCC000000), blurRadius: 10)],
                  )),
              const SizedBox(height: 3),
              Text(track?.artist ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: faint,
                    shadows: [Shadow(color: Color(0xBB000000), blurRadius: 8)],
                  )),
            ],
          ),
        ),
      ),
      if(track!=null) DownloadStatus.track(widget.player.addonService.downloads,track),
      if (track != null && widget.player.addonService.online && track.artist.trim().isNotEmpty) ...[
        const SizedBox(width: 14),
        SizedBox.square(
          dimension: 58,
          child: ClipOval(
            child: ArtistArtwork(
              key: ValueKey('cinema-artist-${track.artist}'),
              artist: track.artist,
              size: 58,
              radius: 29,
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _mobileEmptyArtwork() => PlayerArtworkFallback(widget.player.current);

  Widget _mobileTransport(IconData icon, VoidCallback? action, double size,
      String label, {bool primary = false}) {
    final glyph = Icon(icon, size: size, color: action == null
        ? const Color(0x77FFFFFF) : const Color(0xFFF9F5F8));
    return Semantics(
      button: true, label: label, enabled: action != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: SizedBox(
          width: primary ? 74 : size + 28,
          height: 74,
          child: Center(child: primary
              ? Padding(
                  padding: EdgeInsets.only(left: icon == CupertinoIcons.play_fill ? 4 : 0),
                  child: glyph)
              : glyph),
        ),
      ),
    );
  }

  Widget _playerActions() => Row(children: [
    _playerAction(CupertinoIcons.quote_bubble, 'Lyrics', () => setState(() {
      _mobileLyrics = !_mobileLyrics;
      _mobileQueue = false;
    }), selected: _mobileLyrics),
    // Audio Output also contains Listen Together and its session controls.
    _playerAction(LucideIcons.airplay, 'Audio Output',
        () => showAudioConnectSheet(context, widget.player)),
    _playerAction(LucideIcons.youtube, 'Video', _toggleVideo,
        selected: _video != null),
    _playerAction(CupertinoIcons.list_bullet, 'Queue', () => setState(() {
      _mobileQueue = !_mobileQueue;
      _mobileLyrics = false;
    }), selected: _mobileQueue),
  ]);

  Widget _playerAction(IconData icon, String label, VoidCallback action,
      {bool? selected}) {
    final active = selected == true;
    const color = Color(0xFFF5E7F2);
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        toggled: selected,
        onTap: action,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: action,
          child: SizedBox(
            height: 48,
            child: Center(child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 40, height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? const Color(0xD9FFFFFF) : const Color(0x00FFFFFF),
              ),
              child: Icon(icon, size: 22, color: active ? OrchidStyle.ink : color),
            )),
          ),
        ),
      ),
    );
  }

  Widget _mobileProgress() => StreamBuilder<Duration>(
        stream: widget.player.player.progressStream,
        initialData: widget.player.player.position,
        builder: (context, snapshot) {
          final duration = widget.player.player.duration ??
              Duration(seconds: widget.player.current?.duration ?? 0);
          final canSeek = widget.player.player.duration != null && !widget.player.resolving;
          final maxMs = duration.inMilliseconds;
          final position = snapshot.data ?? Duration.zero;
          final fraction = maxMs > 0
              ? (position.inMilliseconds / maxMs).clamp(0.0, 1.0).toDouble()
              : 0.0;
          return Column(children: [
            LayoutBuilder(
                builder: (context, bounds) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: canSeek && maxMs > 0
                          ? (details) => _mobileSeek(
                              details.localPosition.dx, bounds.maxWidth, maxMs)
                          : null,
                      onHorizontalDragUpdate: canSeek && maxMs > 0
                          ? (details) => _mobileSeek(
                              details.localPosition.dx, bounds.maxWidth, maxMs)
                          : null,
                      child: SizedBox(
                          height: 34,
                          child: Center(
                            child: Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  Container(
                                      height: 6,
                                      decoration: BoxDecoration(
                                          color: const Color(0x4CFFFFFF),
                                          borderRadius:
                                              BorderRadius.circular(8))),
                                  FractionallySizedBox(
                                      widthFactor: fraction,
                                      child: Container(
                                          height: 6,
                                          decoration: BoxDecoration(
                                              color: const Color(0xCFFFFFFF),
                                              borderRadius:
                                                  BorderRadius.circular(8)))),

                                ]),
                          )),
                    )),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(_fmt(position),
                  style:
                      const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
              Flexible(child: PlaybackSource(widget.player)),
              Text(
                  maxMs == 0 ? '–:––' : '-${_fmt(Duration(milliseconds: (maxMs - position.inMilliseconds).clamp(0, maxMs).toInt()))}',
                  style:
                      const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
            ]),
          ]);
        },
      );

  void _mobileSeek(double x, double width, int durationMs) {
    if (width <= 0 || durationMs <= 0) return;
    final at = (x / width).clamp(0.0, 1.0);
    widget.player.seek(Duration(milliseconds: (at * durationMs).round()));
  }

  Widget _mobileVolume() => Row(children: [
        const Icon(CupertinoIcons.speaker_fill, size: 15, color: Color(0xBFFFFFFF)),
        const SizedBox(width: 12),
        Expanded(
            child: LayoutBuilder(
          builder: (context, bounds) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) =>
                _mobileSetVolume(d.localPosition.dx, bounds.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _mobileSetVolume(d.localPosition.dx, bounds.maxWidth),
            child: SizedBox(
              height: 38,
              child: Center(
                  child: Stack(children: [
                Container(
                    height: 6,
                    decoration: BoxDecoration(
                        color: const Color(0x4CFFFFFF),
                        borderRadius: BorderRadius.circular(8))),
                FractionallySizedBox(
                    widthFactor: widget.player.volume.clamp(0.0, 1.0),
                    child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                            color: const Color(0xCFFFFFFF),
                            borderRadius: BorderRadius.circular(8)))),
              ])),
            ),
          ),
        )),
        const SizedBox(width: 12),
        const Icon(CupertinoIcons.speaker_3_fill, size: 19, color: Color(0xBFFFFFFF)),
      ]);

  void _mobileSetVolume(double x, double width) {
    if (width <= 0) return;
    widget.player.setVolume((x / width).clamp(0.0, 1.0));
  }

  void _minimize() => Navigator.of(context).maybePop();

  Widget _desktopButton(IconData icon, String label, VoidCallback? action,
          {double size = 20, bool selected = false, bool filled = false}) =>
      Tooltip(
        tooltip: (context) => TooltipContainer(child: Text(label)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: Color(selected ? 0xD9FFFFFF : filled ? 0x29FFFFFF : 0x00FFFFFF),
            shape: BoxShape.circle,
          ),
          child: Semantics(
            button: true, label: label, toggled: selected,
            child: IconButton.ghost(
              onPressed: action,
              icon: Icon(icon, size: size, color: selected ? OrchidStyle.ink : null),
            ),
          ),
        ),
      );

  Widget _stillArtwork(TrackResult? track) => track == null
      ? _mobileEmptyArtwork()
      : PlayerArtwork(widget.player.addonService.downloads, track);

  Widget _desktopCover(TrackResult? track, double side) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: side,
        child: _mainCover(track),
      ),
    );
  }

  Widget _playbackFailure() {
    final failure = widget.player.error;
    if (failure == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        liveRegion: true,
        child: PlayerGlass(
            radius: 18,
            child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Could not play this song').semiBold(),
            const SizedBox(height: 4),
            Text(failure).small(),
            const SizedBox(height: 8),
            PrimaryButton(
                onPressed: widget.player.togglePlayPause,
                child: const Text('Retry')),
          ]),
        )),
      ),
    );
  }

  Widget _desktopControls(TrackResult? track, double width) => SizedBox(
        width: width,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(track?.title ?? 'No track playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 20, letterSpacing: -.3, fontWeight: FontWeight.w700)),
                  if (track != null)
                    Text([
                      track.artist,
                      if (track.album?.trim().isNotEmpty == true) track.album!,
                    ].join(' — '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 17)),
                ])),
            if(track!=null) DownloadStatus.track(widget.player.addonService.downloads,track),
            if (track != null && widget.library != null)
              ListenableBuilder(
                  listenable: widget.library!,
                  builder: (context, _) {
                    final song = SavedSong(track.title, track.artist,
                        album: track.album,
                        artwork: track.artworkUrl,
                        duration: track.duration);
                    final liked = widget.library!.isFavorite(song);
                    return _desktopButton(
                        liked ? CupertinoIcons.star_fill : CupertinoIcons.star,
                        liked ? 'Remove favorite' : 'Favorite',
                        () => widget.library!.toggleFavorite(song),
                        size: 17, filled: true);
                  }),
            if (track != null && widget.library != null) ...[
              const SizedBox(width: 9),
              SongContextMenu(
                track: track,
                player: widget.player,
                library: widget.library!,
                openOnTap: true,
                showMenuButton: false,
                child: Semantics(
                  button: true, label: 'More options',
                  child: Container(
                    width: 36, height: 36,
                    decoration: const BoxDecoration(
                      color: Color(0x29FFFFFF), shape: BoxShape.circle),
                    child: const Icon(CupertinoIcons.ellipsis, size: 17))),
              ),
            ],
          ]),
          _playbackFailure(),
          const SizedBox(height: 8),
          _mobileProgress(),
          Center(
              child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                _desktopButton(
                    LucideIcons.shuffle, 'Shuffle', widget.player.toggleShuffle,
                    size: 17, selected: widget.player.shuffleEnabled),
                _desktopButton(CupertinoIcons.backward_fill, 'Previous track',
                    widget.player.playPrevious,
                    size: 28),
                if (widget.player.playbackLoading)
                  const SizedBox.square(
                      dimension: 44,
                      child: Center(child: OrchidLoadingIndicator()))
                else
                  _desktopButton(
                      widget.player.player.playing
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      widget.player.player.playing ? 'Pause' : 'Play',
                      widget.player.togglePlayPause,
                      size: 40),
                _desktopButton(CupertinoIcons.forward_fill, 'Next track',
                    widget.player.hasNext ? widget.player.playNext : null,
                    size: 28),
                _desktopButton(
                    widget.player.repeatMode == OrchidRepeatMode.one
                        ? LucideIcons.repeat1
                        : LucideIcons.repeat,
                    'Repeat',
                    widget.player.cycleRepeatMode,
                    size: 17,
                    selected: widget.player.repeatMode != OrchidRepeatMode.off),
              ])),
        ]),
      );

  Widget _playerPill(List<Widget> children) => PlayerGlass(child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    child: Row(mainAxisSize: MainAxisSize.min, children: children)));

  // Lyrics and the queue share the space beside the artwork.
  void _showDesktop({bool lyrics = false, bool queue = false}) => setState(() {
    _desktopLyrics = lyrics && !_desktopLyrics;
    _desktopQueue = queue && !_desktopQueue;
  });

  Widget _desktopNowPlaying() {
    final track = widget.player.current;
    return Scaffold(
        child: LiquidArtworkBackground(
      artwork: track == null ? null : _stillArtwork(track),
      intensity: 1,
      immersive: true,
      child: SafeArea(
          child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(children: [
            _playerPill([_desktopButton(CupertinoIcons.chevron_down,
              'Minimize player', _minimize, size: 18)]),
            const Spacer(),
            _playerPill([
            _desktopButton(LucideIcons.youtube,
                VideoCover.supported ? 'Video' : 'Watch on YouTube',
                widget.player.current == null ? null : _toggleVideo,
                selected: _video != null),
            _desktopButton(LucideIcons.airplay, 'Audio output',
                () => showAudioConnectSheet(context, widget.player)),
            _desktopButton(
                LucideIcons.usersRound,
                'Listen together',
                () => showAudioConnectSheet(context, widget.player,
                    listenTogether: true)),
            _desktopButton(CupertinoIcons.photo, 'Artwork settings', _showOptions),
            const SizedBox(width: 8),
            SizedBox(width: 128, child: _mobileVolume()),
            const SizedBox(width: 9),
            ]),
          ]),
        ),
        Expanded(child: Stack(fit: StackFit.expand, children: [
          LayoutBuilder(builder: (context, bounds) {
          final panel = _desktopLyrics || _desktopQueue;
          final margin = (bounds.maxWidth * .09).clamp(28.0, 140.0).toDouble();
          final gap = (bounds.maxWidth * .065).clamp(32.0, 124.0).toDouble();
          final available = bounds.maxWidth - 2 * margin;
          final coverSize =
              ((panel ? (available - gap) * .43 : available)
                      .clamp(0.0, (bounds.maxHeight - 190).clamp(80.0, 620.0)))
                  .toDouble();
          final contentWidth = coverSize.clamp(232.0, available).toDouble();
          return Padding(
            padding: EdgeInsets.fromLTRB(margin, 8, margin, 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Center(
                  child: SingleChildScrollView(
                      child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _desktopCover(track, coverSize),
                  _desktopControls(track, contentWidth)
                ],
              ))),
              if (_desktopQueue) ...[
                SizedBox(width: gap),
                Expanded(child: Align(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: QueuePanelBody(player: widget.player,
                    library: widget.library)))),
              ],
              if (_desktopLyrics) ...[
                SizedBox(width: gap),
                Expanded(
                    child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: _lyricsBody(
                      fontScale: (bounds.maxWidth / 1100)
                          .clamp(1.25, 2.05)
                          .toDouble()),
                )),
              ],
            ]),
          );
        }),
          Positioned(right: 20, bottom: 18, child: _playerPill([
            _desktopButton(CupertinoIcons.quote_bubble, 'Lyrics',
                () => _showDesktop(lyrics: true), selected: _desktopLyrics),
            _desktopButton(CupertinoIcons.list_bullet, 'Queue',
                () => _showDesktop(queue: true), selected: _desktopQueue),
          ])),
        ])),
      ])),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 720 || size.shortestSide < 500;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_optionsOverlay != null) {
            _closeOptions();
          } else {
            _minimize();
          }
        }
      },
      child: Focus(
          autofocus: true,
          child: ListenableBuilder(
            listenable: widget.player,
            builder: (context, _) => compact
                ? PlayerDismissGestures(
                    downStartFraction:
                        _showingPanel && !_mobileControlsHidden ? .17 : .65,
                    onDismiss: _minimize,
                    child: _mobileNowPlaying(context),
                  )
                : _desktopNowPlaying(),
          )),
    );
  }
}
