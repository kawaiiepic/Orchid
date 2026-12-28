import '../widgets/browse_spotlight.dart';
import '../widgets/download_status.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../services/artist_image_service.dart';
import '../widgets/liquid_artwork_background.dart';
import '../widgets/mobile_catalog_header.dart';
import '../widgets/orchid_hover_menu.dart';
import '../services/orchid_share.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/orchid_hover_zoom.dart';
import '../widgets/orchid_detail_header.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/music_catalog_service.dart';
import '../services/orchid_account.dart';
import '../services/music_library.dart';
import '../services/player_service.dart';
import '../widgets/orchid_style.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/content_drawer.dart';
import '../widgets/track_duration.dart';

void openArtistPage(BuildContext context, {
  required String artist,
  String? artwork,
  OrchidAccount? account,
  required PlayerService player,
  required AddonService addonService,
  required List<InstalledAddon> addons,
  required MusicLibrary library,
}) {
  showContentDrawer(context, musicDetail: true, immersive: true, builder: (_) => ArtistDetailPage(
    artist:artist, artwork:artwork, account:account, player:player,
    addonService:addonService, addons:addons, library:library,
  ));
}

void openAlbumPage(BuildContext context, {
  required String artist,
  required String album,
  String? artwork,
  int? collectionId,
  required PlayerService player,
  required AddonService addonService,
  required List<InstalledAddon> addons,
  required MusicLibrary library,
}) {
  showContentDrawer(context, musicDetail: true, paper: true, behindPlayer: true, builder: (_) => AlbumDetailPage(
    artist:artist, album:album, artwork:artwork,
    collectionId:collectionId, player:player,
    addonService:addonService, addons:addons, library:library,
  ));
}

Widget _cover(BuildContext context, String? artwork, {
  double size = 128,
  bool zoomOnHover = false,
  String artist = '',
  String title = '',
}) {
  Widget fallback() => SizedBox.square(dimension: size,
    child: ClipRRect(borderRadius: BorderRadius.circular(12), child: sleeveFallback(artist, title)));
  if (artwork == null || !artwork.startsWith('https://')) return fallback();
  return ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Builder(builder: (context) {
      final image = Image.network(
        artwork, width: size, height: size, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
      );
      return zoomOnHover ? OrchidHoverZoom(child: image) : image;
    }),
  );
}

/// Only reveal the video play overlay while the artwork is hovered.
class _HoverMusicVideoArtwork extends StatefulWidget {
  final String? artwork;

  const _HoverMusicVideoArtwork({this.artwork});

  @override
  State<_HoverMusicVideoArtwork> createState() =>
      _HoverMusicVideoArtworkState();
}

class _HoverMusicVideoArtworkState extends State<_HoverMusicVideoArtwork> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: SizedBox(
        width: 220,
        height: 124,
        child: Stack(fit: StackFit.expand, children: [
          if (widget.artwork?.startsWith('https://') == true)
            Image.network(widget.artwork!, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: OrchidStyle.panel))
          else
            const ColoredBox(color: OrchidStyle.panel),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _hovered ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: const Center(
                child: Icon(LucideIcons.play,
                  size: 29, color: Color(0xFFF9F5FF)),
              ),
            ),
          ),
        ]),
      ),
    ),
  );
}

String _grouped(int value) => value.toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

String _catalogDuration(List<TrackResult> tracks) {
  final available=tracks.where((t)=>(t.duration??0)>0).toList();
  if(available.isEmpty)return '';
  final total=available.fold<int>(0,(sum,t)=>sum+t.duration!);
  final minutes=total~/60;
  return minutes>=60 ? '${minutes~/60} hr ${minutes%60} min' : '$minutes min';
}

Widget _musicHeader(BuildContext context, {
  required String eyebrow,
  required String title,
  required String subtitle,
  Widget? subtitleContent,
  required Widget artwork,
  required Widget actions,
}) => OrchidDetailHeader(
  eyebrow: eyebrow,
  title: title,
  subtitle: subtitle,
  subtitleContent: subtitleContent,
  artwork: artwork,
  actions: actions,
);

Widget _trackTile(BuildContext context, TrackResult song, {
  required PlayerService player, required AddonService addonService,
  required List<InstalledAddon> addons, required MusicLibrary library,
  int? number, List<TrackResult>? albumTracks, bool showAlbum = false,
}) => _CatalogTrackTile(
  albumTracks: albumTracks,
  showAlbum: showAlbum,
  song: song,
  player: player,
  addonService: addonService,
  addons: addons,
  library: library,
  number: number,
);

/// A single hover surface wraps the complete row, including the ellipsis.
/// Avoid a ghost Button here: its independent hover highlight disappears
/// when the pointer enters the context menu button.
class _CatalogTrackTile extends StatefulWidget {
  final TrackResult song;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final MusicLibrary library;
  final int? number;
  final List<TrackResult>? albumTracks;
  final bool showAlbum;

  const _CatalogTrackTile({
    required this.song,
    required this.player,
    required this.addonService,
    required this.addons,
    required this.library,
    this.number,
    this.albumTracks,
    this.showAlbum = false,
  });

  @override
  State<_CatalogTrackTile> createState() => _CatalogTrackTileState();
}

class _CatalogTrackTileState extends State<_CatalogTrackTile> {
  bool _hovered = false;

  void _play() {
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(widget.song, fromQueue: widget.albumTracks).catchError((Object error) {
      debugPrint('[Orchid Catalog] Playback failed: $error');
    });
  }

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final albumRow = widget.albumTracks != null;
    return MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: _hovered
            ? Theme.of(context).colorScheme.foreground.withValues(alpha: .07)
            : const Color(0x00000000),
        borderRadius: mobile ? null : BorderRadius.circular(9),
        border: mobile || albumRow ? Border(bottom: BorderSide(
          width: .5, color: Theme.of(context).colorScheme.border)) : null,
      ),
      child: SongContextMenu(
        track: widget.song,
        player: widget.player,
        library: widget.library,
        addonService: widget.addonService,
        addons: widget.addons,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _play,
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: EdgeInsets.symmetric(
                horizontal: mobile ? 0 : 8, vertical: 8),
              child: Row(children: [
                if (widget.number != null) ...[
                  SizedBox(
                    width: 24,
                    child: Center(
                      child: _hovered
                          ? Icon(LucideIcons.play,
                              size: 12, color: Theme.of(context).colorScheme.primary)
                          : Text('${widget.number}',
                              textAlign: TextAlign.center).muted(),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!albumRow) ...[
                  DownloadCover.track(widget.addonService.downloads, widget.song,
                    size: 42, fallback: _cover(context, widget.song.artworkUrl, size: 42, artist: widget.song.artist, title: widget.song.title)),
                  const SizedBox(width: 12),
                ],
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.song.title, maxLines: 1,
                      overflow: TextOverflow.ellipsis, style: TextStyle(
                        fontSize: 16,
                        fontWeight: albumRow ? FontWeight.w500 : FontWeight.w600)),
                    if (!albumRow)
                      Text(widget.showAlbum && widget.song.album?.isNotEmpty == true
                          ? widget.song.album! : widget.song.artist, maxLines: 1,
                        overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)),
                  ],
                )),
                const SizedBox(width: 8),
                DownloadStatus.track(widget.addonService.downloads, widget.song),
                if (!mobile || albumRow) SizedBox(
                  width: 49,
                  child: Text(
                    trackDurationLabel(widget.song.duration) ?? '',
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                  ).xSmall().muted(),
                ),
                // The menu overlays this reserved area, without shifting
                // or recoloring the rest of the song row.
                const SizedBox(width: 44),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  }
}

class ArtistDetailPage extends StatefulWidget {
  final String artist;
  final String? artwork;
  final OrchidAccount? account;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final MusicLibrary library;
  const ArtistDetailPage({
    super.key, required this.artist, this.artwork, this.account,
    required this.player, required this.addonService,
    required this.addons, required this.library,
  });
  @override
  State<ArtistDetailPage> createState() => _ArtistDetailPageState();
}

class _ArtistDetailPageState extends State<ArtistDetailPage> {
  late Future<ArtistCatalog> _catalog;
  // Release sections opened from a shelf into the full grid.
  final _expanded = <String>{};

  @override
  void initState() {
    super.initState();
    _refreshArtist();
  }

  void _refreshArtist({bool refresh = false}) {
    final catalog = MusicCatalogService.instance;
    final signedIn = widget.library.account;
    if (widget.account != null) {
      _catalog = catalog.appleArtist(widget.account!, widget.artist);
    } else if (signedIn != null && signedIn.signedIn) {
      _catalog = catalog.enrichedArtist(signedIn, widget.artist, refresh: refresh);
    } else {
      _catalog = catalog.artist(widget.artist, refresh: refresh);
    }
  }

  void _playArtist(List<TrackResult> tracks) {
    if (tracks.isEmpty) return;
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(tracks.first, fromQueue: tracks).catchError(
      (Object error) => debugPrint('[Orchid Artist] Play failed: $error'),
    );
  }

  Future<void> _playArtistRadio(ArtistCatalog catalog) async {
    final radio = [...catalog.songs];
    // Include related artists where possible. If catalog lookups fail,
    // the artist's available tracks still form a playable station.
    if (catalog.similarArtists.isNotEmpty) {
      try {
        final related = await Future.wait(
          catalog.similarArtists.take(3).map((artist) =>
            MusicCatalogService.instance.searchTracks(artist)),
        );
        for (var i = 0; i < related.length; i++) {
          final name = catalog.similarArtists[i].trim().toLowerCase();
          radio.addAll(related[i].where((song) =>
            song.artist.trim().toLowerCase() == name).take(5));
        }
      } catch (error) {
        debugPrint('[Orchid Artist] Related tracks unavailable: $error');
      }
    }
    if (radio.isEmpty) return;
    final unique = <String, TrackResult>{};
    for (final song in radio) {
      unique.putIfAbsent(
        '${song.artist.toLowerCase()}|${song.title.toLowerCase()}',
        () => song);
    }
    final queue = unique.values.toList()..shuffle();
    if (!mounted) return;
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(queue.first, fromQueue: queue).catchError(
      (Object error) => debugPrint('[Orchid Artist] Radio failed: $error'),
    );
  }

  Widget _releases(String title, List<MusicAlbum> items) {
    final open = _expanded.contains(title);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrchidSectionHeader(title: title,
        trailing: items.length <= 3 ? null : GhostButton(
          onPressed: () => setState(() =>
            open ? _expanded.remove(title) : _expanded.add(title)),
          child: Text(open ? 'Show Less' : 'See All (${items.length})',
            style: TextStyle(fontSize: 14,
              color: Theme.of(context).colorScheme.primary)))),
      LayoutBuilder(builder: (context, bounds) {
        final compact = bounds.maxWidth < 540;
        final gap = compact ? 13.0 : 20.0;
        final columns = compact ? 2 : (bounds.maxWidth / 210).floor();
        final side = open ? (bounds.maxWidth - gap * (columns - 1)) / columns
            : compact ? 164.0 : 186.0;
        if (open) {
          return Wrap(spacing: gap, runSpacing: 20, children: [
            for (final album in items) _releaseCard(album, side),
          ]);
        }
        return SizedBox(
          height: side + 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: items.length,
            separatorBuilder: (_, __) => SizedBox(width: gap),
            itemBuilder: (_, index) => _releaseCard(items[index], side),
          ),
        );
      }),
    ]);
  }

  void _openAlbum(MusicAlbum album) => openAlbumPage(context,
    artist: album.artist, album: album.title,
    artwork: album.artwork, collectionId: album.id,
    player: widget.player, addonService: widget.addonService,
    addons: widget.addons, library: widget.library);

  Widget _releaseCard(MusicAlbum album, double side) => SizedBox(
    width: side,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openAlbum(album),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _cover(context, album.artwork, size: side, artist: album.artist, title: album.title, zoomOnHover: true),
            const SizedBox(height: 8),
            Text(album.title, maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15,
                color: Theme.of(context).colorScheme.foreground)),
            Text(album.releaseType == 'single' ? 'Single' :
                 album.releaseType == 'ep' ? 'EP' : 'Album',
              style: TextStyle(fontSize: 14,
                color: Theme.of(context).colorScheme.mutedForeground)),
          ],
        ),
      ),
    ),
  );

  /// Newest release beside the top songs, as on Apple Music's desktop page.
  Widget _featuredAlbum(MusicAlbum album) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OrchidSectionHeader(title: 'Featured ${album.releaseType == 'ep'
          ? 'EP' : album.releaseType == 'single' ? 'Single' : 'Album'}'),
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openAlbum(album),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _cover(context, album.artwork, size: 214, artist: album.artist,
              title: album.title, zoomOnHover: true),
            const SizedBox(height: 10),
            Text(album.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (album.trackCount != null)
              Text('${album.trackCount} ${album.trackCount == 1 ? 'song' : 'songs'}',
                style: TextStyle(fontSize: 14,
                  color: Theme.of(context).colorScheme.mutedForeground)),
          ]),
        ),
      ),
    ],
  );

  Widget _popularTracks(List<TrackResult> songs) {
    if (songs.isEmpty) {
      return const Text('No popular tracks available yet.').muted();
    }
    final popular = songs.take(10).toList();
    return LayoutBuilder(builder: (context, bounds) {
      Widget tile(int index) => _trackTile(context, popular[index],
        showAlbum: true,
        number: MediaQuery.sizeOf(context).width < 600 ? null : index + 1,
        player: widget.player, addonService: widget.addonService,
        addons: widget.addons, library: widget.library);
      if (bounds.maxWidth < 560) {
        return Column(children: [
          for (var i = 0; i < popular.length; i++) tile(i),
        ]);
      }
      final split = (popular.length + 1) ~/ 2;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: [
          for (var i = 0; i < split; i++) tile(i),
        ])),
        const SizedBox(width: 22),
        Expanded(child: Column(children: [
          for (var i = split; i < popular.length; i++) tile(i),
        ])),
      ]);
    });
  }

  Widget _similarArtists(List<String> artists) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final artist in artists)
        Padding(
          padding: const EdgeInsets.only(right: 20),
          child: SizedBox(
            width: 132,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openArtistPage(context,
                  artist: artist, account: widget.account,
                  player: widget.player, addonService: widget.addonService,
                  addons: widget.addons, library: widget.library),
                child: Column(children: [
                  ArtistArtwork(artist: artist, size: 132, radius: 66),
                  const SizedBox(height: 9),
                  Text(artist, textAlign: TextAlign.center,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15)),
                ]),
              ),
            ),
          ),
        ),
    ]),
  );

  Widget _musicVideos(List<ArtistMusicVideo> videos) {
    if (videos.isEmpty) {
      return const Text('No music videos available from the catalog.').muted();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [
      for (final video in videos)
        Padding(
          padding: const EdgeInsets.only(right: 20),
          child: SizedBox(
          width: 220,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: video.url == null ? null : () async {
              final url = Uri.tryParse(video.url!);
              if (url != null && url.scheme == 'https') {
                await launchUrl(url, mode: LaunchMode.externalApplication);
              }
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HoverMusicVideoArtwork(artwork: video.artwork),
                const SizedBox(height: 8),
                Text(video.title, maxLines: 2,
                  overflow: TextOverflow.ellipsis).semiBold(),
                const SizedBox(height: 3),
                const Text('Music video').small().muted(),
              ],
            ),
          ),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ArtistCatalog>(
    future: _catalog,
    builder: (context, snapshot) {
      final catalog = snapshot.data;
      final tracks = catalog?.songs ?? <TrackResult>[];
      final genres = catalog?.genres ?? <String>[];
      final singlesAndEps = catalog?.albums.where(
        (album) => album.releaseType != 'album').toList() ?? <MusicAlbum>[];
      // Keep singles after EPs within the final releases section.
      singlesAndEps.sort((a, b) => (a.releaseType == 'single' ? 1 : 0)
          .compareTo(b.releaseType == 'single' ? 1 : 0));
      final albums = catalog?.albums.where(
        (album) => album.releaseType == 'album').toList() ?? <MusicAlbum>[];
      final mobile = MediaQuery.sizeOf(context).width < 600;
      final featured = albums.firstOrNull ?? singlesAndEps.firstOrNull;
      final content = ListView(
        padding: mobile
            ? EdgeInsets.fromLTRB(18, 0, 18, OrchidStyle.iosDockClearance(context) + 16)
            : EdgeInsets.fromLTRB(28, 0, 28, OrchidStyle.playerClearance(context) + 28),
        children: [
            MobileArtistHeader(
              bleed: mobile ? 18 : 28,
              caption: [
                if (genres.isNotEmpty) genres.take(3).join(' · '),
                if (catalog?.monthlyListeners != null) '${_grouped(catalog!.monthlyListeners!)} monthly listeners',
              ].join('  •  '),
              artist: widget.artist, artwork: widget.artwork,
              play: tracks.isEmpty ? null : () => _playArtist(tracks),
              radio: catalog == null || tracks.isEmpty ? null : () => _playArtistRadio(catalog),
              follow: ListenableBuilder(listenable: widget.library, builder: (_, __) {
                final saved = widget.library.isArtistSaved(widget.artist);
                return CatalogGlassAction(
                  saved ? CupertinoIcons.star_fill : CupertinoIcons.star,
                  saved ? 'Unfollow artist' : 'Follow artist',
                  () => widget.library.toggleArtistSaved(widget.artist, artwork: widget.artwork),
                );
              }),
            ),
            if (mobile && featured != null) ...[
              const SizedBox(height: 24),
              Semantics(button: true, child: GestureDetector(
                onTap: () => openAlbumPage(context, artist: featured.artist,
                  album: featured.title, artwork: featured.artwork, collectionId: featured.id,
                  player: widget.player, addonService: widget.addonService,
                  addons: widget.addons, library: widget.library),
                child: BrowseGlass(radius: 21, overArt: true, child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Row(children: [
                    _cover(context, featured.artwork, size: 62, artist: featured.artist, title: featured.title),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('FEATURED ${featured.releaseType.toUpperCase()}',
                        style: const TextStyle(color: OrchidStyle.musicSecondary, fontSize: 11)),
                      Text(featured.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      if (featured.trackCount != null) Text('${featured.trackCount} tracks').small().muted(),
                    ])),
                    const Icon(LucideIcons.chevronRight, size: 17, color: OrchidStyle.musicText),
                  ]),
                )),
              )),
            ],
          const SizedBox(height: 28),
          if (snapshot.connectionState != ConnectionState.done)
            const Center(child: OrchidLoadingIndicator())
          else if (snapshot.hasError) ...[
            Text('Could not load artist: ${snapshot.error}').muted(),
            const SizedBox(height: 12),
            OrchidAdaptiveControls.button(
              onPressed: () => setState(() => _refreshArtist(refresh: true)),
              child: const Text('Retry')),
          ] else if (catalog != null) ...[
            if (tracks.isNotEmpty) ...[
              LayoutBuilder(builder: (context, bounds) {
                final songs = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const OrchidSectionHeader(title: 'Top Songs'),
                    _popularTracks(tracks),
                  ]);
                if (bounds.maxWidth < 760 || featured == null) return songs;
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 214, child: _featuredAlbum(featured)),
                  const SizedBox(width: 32),
                  Expanded(child: songs),
                ]);
              }),
              const SizedBox(height: 28),
            ],
            if (albums.isNotEmpty) ...[
              _releases('Albums', albums),
              const SizedBox(height: 28),
            ],
            if (singlesAndEps.isNotEmpty) ...[
              _releases('Singles & EPs', singlesAndEps),
              const SizedBox(height: 28),
            ],
            if (catalog.musicVideos.isNotEmpty) ...[
              const OrchidSectionHeader(title: 'Music Videos'),
              _musicVideos(catalog.musicVideos),
              const SizedBox(height: 28),
            ],
            if (catalog.similarArtists.isNotEmpty) ...[
              const OrchidSectionHeader(title: 'Similar Artists'),
              _similarArtists(catalog.similarArtists),
              const SizedBox(height: 28),
            ],
            if (catalog.biography?.trim().isNotEmpty == true ||
                catalog.genres.isNotEmpty) ...[
              OrchidSectionHeader(title: 'About ${widget.artist}'),
              if (catalog.biography?.trim().isNotEmpty == true) ...[
                Text(catalog.biography!, style: TextStyle(
                  fontSize: 16, height: 1.55,
                  color: Theme.of(context).colorScheme.foreground)),
                if (catalog.genres.isNotEmpty)
                  const SizedBox(height: 16),
              ],
              if (catalog.genres.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final genre in catalog.genres)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.muted,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(genre, style: TextStyle(
                          fontSize: 13, color: Theme.of(context).colorScheme.foreground)),
                      ),
                  ],
                ),
              const SizedBox(height: 28),
            ],
          ],
        ],
      );
      return CatalogToolbar(
        actions: [
          OrchidHoverAction('Share artist', CupertinoIcons.share,
            () => OrchidShare.artist(widget.artist, context: context)),
          if (tracks.isNotEmpty) OrchidHoverAction('Add top songs to queue',
            LucideIcons.listPlus, () => tracks.take(10).forEach(widget.player.addToQueue)),
        ],
        child: !mobile ? content : FutureBuilder<String?>(
          future: ArtistImageService.instance.imageFor(widget.artist),
          builder: (_, portrait) => LiquidArtworkBackground(
            imageUrl: portrait.data ?? widget.artwork ?? featured?.artwork,
            intensity: .85, immersive: true, child: content),
        ),
      );
    },
  );
}

class AlbumDetailPage extends StatefulWidget {
  final String artist;
  final String album;
  final String? artwork;
  final int? collectionId;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final MusicLibrary library;
  const AlbumDetailPage({
    super.key, required this.artist, required this.album,
    this.artwork, this.collectionId, required this.player,
    required this.addonService, required this.addons, required this.library,
  });
  @override
  State<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

class _AlbumDetailPageState extends State<AlbumDetailPage> {
  late Future<List<TrackResult>> _tracks;
  late Future<ArtistCatalog> _otherReleases;
  @override
  void initState() {
    super.initState();
    _tracks = MusicCatalogService.instance.album(
      widget.artist, widget.album, collectionId: widget.collectionId);
    _otherReleases = MusicCatalogService.instance.artist(widget.artist);
  }

  String _normalized(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  Widget _moreByArtist() => FutureBuilder<ArtistCatalog>(
    future: _otherReleases,
    builder: (context, snapshot) {
      final releases = snapshot.data?.albums.where((release) {
        if (widget.collectionId != null && release.id == widget.collectionId) {
          return false;
        }
        return _normalized(release.title) != _normalized(widget.album) &&
            _normalized(release.artist) == _normalized(widget.artist);
      }).toList() ?? <MusicAlbum>[];
      if (releases.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 30),
          OrchidSectionHeader(title: 'More by ${widget.artist}'),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final release in releases)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: SizedBox(
                      width: 148,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => openAlbumPage(context,
                            artist: release.artist,
                            album: release.title,
                            artwork: release.artwork,
                            collectionId: release.id,
                            player: widget.player,
                            addonService: widget.addonService,
                            addons: widget.addons,
                            library: widget.library),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _cover(context, release.artwork, artist: release.artist, title: release.title,
                                size: 148, zoomOnHover: true),
                              const SizedBox(height: 9),
                              Text(release.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis).semiBold(),
                              const SizedBox(height: 4),
                              Text(release.releaseType == 'single'
                                  ? 'Single'
                                  : release.releaseType == 'ep'
                                      ? 'EP'
                                      : 'Album').small().muted(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<TrackResult>>(
      future: _tracks,
      builder: (context, snapshot) {
        final tracks = snapshot.data ?? [];
        final width = MediaQuery.sizeOf(context).width;
        final mobile = width < 600;
        final artwork = widget.artwork ?? tracks.firstOrNull?.artworkUrl;
        Widget albumCover(double size) {
          final fallback = _cover(context, artwork, size: size, artist: widget.artist, title: widget.album);
          if (tracks.isEmpty) return fallback;
          return DownloadCover.track(widget.addonService.downloads,
            tracks.first, size: size, radius: 12, fallback: fallback);
        }
        void viewArtist() => openArtistPage(context, artist: widget.artist,
          player: widget.player, addonService: widget.addonService,
          addons: widget.addons, library: widget.library);
        void enqueue() => tracks.forEach(widget.player.addToQueue);
        final songs = [for (final track in tracks)
          SavedSong(track.title, track.artist, album: track.album ?? widget.album,
            artwork: track.artworkUrl ?? artwork, duration: track.duration)];
        void playAlbum({bool shuffle = false}) {
          final queue = [...tracks];
          if (shuffle) queue.shuffle();
          widget.player.setAddons(widget.addons);
          widget.player.playTrack(queue.first, fromQueue: queue).catchError((Object error) {
            debugPrint('[Orchid Album] Playback failed: $error');
          });
        }
        final content = ListView(
          padding: mobile ? EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 60,
            18, OrchidStyle.iosDockClearance(context) + 16)
            : EdgeInsets.fromLTRB(24, 24, 24, OrchidStyle.playerClearance(context) + 28),
          children: [
            if (mobile) MobileAlbumHeader(
              cover: albumCover(width * .68),
              title: widget.album, artist: widget.artist,
              openArtist: viewArtist,
              metadata: tracks.isEmpty ? '' : [
                '${tracks.length} tracks',
                if (_catalogDuration(tracks).isNotEmpty) _catalogDuration(tracks),
              ].join(' · '),
              play: tracks.isEmpty ? null : () => playAlbum(),
              shuffle: tracks.isEmpty ? null : () => playAlbum(shuffle: true),
              enqueue: tracks.isEmpty ? null : enqueue,
              trailing: ListenableBuilder(listenable: widget.library, builder: (_, __) {
                final saved = songs.isNotEmpty && songs.every(widget.library.isInLibrary);
                return CatalogGlassAction(saved ? CupertinoIcons.check_mark : CupertinoIcons.plus,
                  saved ? 'Saved to Library' : 'Add album to Library',
                  saved || songs.isEmpty ? null : () => widget.library.addAlbumToLibrary(songs));
              }),
            ) else _musicHeader(context,
              eyebrow:'Album',
              title:widget.album,
              subtitle: widget.artist,
              subtitleContent: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 5,
                runSpacing: 4,
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => openArtistPage(context,
                        artist: widget.artist,
                        player: widget.player,
                        addonService: widget.addonService,
                        addons: widget.addons,
                        library: widget.library),
                      child: Text(widget.artist, style: TextStyle(
                        color: Theme.of(context).colorScheme.foreground,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      )),
                    ),
                  ),
                  if (tracks.isNotEmpty) Text('· ${tracks.length} ${tracks.length == 1 ? 'track' : 'tracks'}'
                    '${_catalogDuration(tracks).isNotEmpty ? ' · ${_catalogDuration(tracks)}' : ''}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.mutedForeground, fontSize: 15)),
                ],
              ),
              artwork: albumCover(232),
              actions: Wrap(spacing: 10, runSpacing: 10, children: [
                OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: tracks.isEmpty ? null : () => playAlbum(),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.play, size: 17),
                    SizedBox(width: 8),
                    Text('Play'),
                  ]),
                ),
                OrchidAdaptiveControls.button(
                  onPressed: tracks.isEmpty ? null : () => playAlbum(shuffle: true),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.shuffle, size: 17),
                    SizedBox(width: 8),
                    Text('Shuffle'),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height:28),
            if (snapshot.connectionState != ConnectionState.done)
              const Center(child: OrchidLoadingIndicator())
            else if (snapshot.hasError || tracks.isEmpty) ...[
              Text(snapshot.hasError
                  ? 'Could not load album: ${snapshot.error}'
                  : 'No tracks found for this album.').muted(),
              const SizedBox(height: 12),
              OrchidAdaptiveControls.button(
                onPressed: () => setState(() {
                  _tracks = MusicCatalogService.instance.album(
                    widget.artist, widget.album,
                    collectionId: widget.collectionId, refresh: true);
                }),
                child: const Text('Retry'),
              ),
            ] else ...[
              ...tracks.asMap().entries.map((entry) => _trackTile(
                  context, entry.value, number: entry.key + 1, albumTracks: tracks,
                  player: widget.player, addonService: widget.addonService,
                  addons: widget.addons, library: widget.library)),
            ],
            _moreByArtist(),
          ],
        );
        if (!mobile) return content;
        return CatalogToolbar(
          onShare: () => OrchidShare.album(widget.collectionId, widget.artist, widget.album, context: context),
          actions: [
            OrchidHoverAction('View artist', CupertinoIcons.person, viewArtist),
            if (tracks.isNotEmpty) OrchidHoverAction('Add album to queue', LucideIcons.listPlus, enqueue),
          ],
          child: AlbumPaper(artwork: artwork, child: content),
        );
      },
    );
}
