import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../widgets/browse_spotlight.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../widgets/browse_refresh_list.dart';
import '../widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/music_library.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../widgets/apple_cover.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/orchid_style.dart';
import '../widgets/song_context_menu.dart';
import 'music_detail_pages.dart';

/// Catalog-driven browsing, intentionally separate from keyword search.
class DiscoverScreen extends StatefulWidget {
  final Widget header;
  final OrchidAccount account;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final MusicLibrary library;

  const DiscoverScreen({
    super.key,
    required this.header,
    required this.account,
    required this.player,
    required this.addonService,
    required this.addons,
    required this.library,
  });

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  Map<String, dynamic>? home;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await widget.account.orchidHome();
      if (mounted) setState(() => home = result);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, dynamic>> _items(String key) {
    final raw = home?[key];
    if (raw is! List) return [];
    return raw.whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item)).toList();
  }

  TrackResult _chartTrack(Map<String, dynamic> item) => TrackResult(
    id: (item['id'] ?? '${item['artist']}|${item['title']}').toString(),
    title: (item['title'] ?? '').toString(),
    artist: (item['artist'] ?? '').toString(),
    album: item['album']?.toString(),
    artworkUrl: (item['image'] ?? item['artwork'])?.toString(),
    duration: int.tryParse('${item['duration']}'),
    sourceId: 'orchid-discover',
    sourceName: 'Discover',
  );

  Widget _tracks() {
    final tracks = _items('charts').map(_chartTrack)
        .where((song) => song.title.isNotEmpty && song.artist.isNotEmpty)
        .take(20).toList();
    if (tracks.isEmpty) {
      return _pageInset(const Text('New recommendations will appear here soon.').muted());
    }
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 850;
    final rows = tracks.length.clamp(1, 4);
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth >= 1050 ? 3 : box.maxWidth >= 660 ? 2 : 1;
      final peek = tracks.length > rows * columns ? 40 : 0;
      final width = (box.maxWidth - (compact ? 32 : 0) - 22 * (columns - 1) - peek) / columns;
      return SizedBox(
        height: rows * 68.0,
        child: GridView.builder(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 0),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: rows, mainAxisExtent: width, mainAxisSpacing: 22),
          itemCount: tracks.length,
          itemBuilder: (context, index) {
            final song = tracks[index];
            return SongContextMenu(
              track: song, player: widget.player, library: widget.library,
              addonService: widget.addonService, addons: widget.addons,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  widget.player.setAddons(widget.addons);
                  widget.player.playTrack(song, fromQueue: tracks).catchError(
                    (Object e) => debugPrint('[Orchid Discover] Playback failed: $e'));
                },
                child: Row(children: [
                  DownloadCover.track(widget.addonService.downloads, song, size: 52,
                    fallback: AppleCover(artist: song.artist, name: song.title,
                      placeholder: sleeveFallback(song.artist, song.title, song.album),
                      fallbackUrl: song.artworkUrl, size: 52, radius: 7, zoomOnHover: true)),
                  SizedBox(width: 40, child: Text('${index + 1}',
                    textAlign: TextAlign.center, style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700))),
                  Expanded(child: Container(
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(border: Border(
                      bottom: BorderSide(color: scheme.border, width: .5))),
                    padding: const EdgeInsets.only(right: 40),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                          DownloadStatus.track(widget.addonService.downloads, song),
                        ]),
                        const SizedBox(height: 2),
                        Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: scheme.mutedForeground)),
                      ]),
                  )),
                ]),
              ),
            );
          },
        ),
      );
    });
  }

  Widget _artists() {
    final artists = _items('artists');
    if (artists.isEmpty) return const SizedBox.shrink();
    final compact = MediaQuery.sizeOf(context).width < 850;
    return SizedBox(
      height: compact ? 160 : 192,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: MediaQuery.sizeOf(context).width < 850 ? 16 : 0),
        children: [
          for (final item in artists.take(14))
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openArtistPage(context,
                artist: (item['name'] ?? '').toString(),
                artwork: item['image']?.toString(),
                account: widget.account,
                player: widget.player, addonService: widget.addonService,
                addons: widget.addons, library: widget.library),
              child: SizedBox(
                width: compact ? 122 : 160,
                child: Column(children: [
                  ClipOval(child: ArtistArtwork(
                    artist: (item['name'] ?? '').toString(),
                    fallbackUrl: item['image']?.toString(),
                    size: compact ? 104 : 132, radius: 66, zoomOnHover: true)),
                  const SizedBox(height: 7),
                  Text((item['name'] ?? '').toString(),
                    textAlign: TextAlign.center,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _albums() {
    final albums = _items('featuredAlbums').take(14).toList();
    final compact = MediaQuery.sizeOf(context).width < 850;
    return LayoutBuilder(builder: (context, box) {
      final inset = compact ? 16.0 : 0.0;
      final space = box.maxWidth - inset * 2;
      final columns = space >= 1000 ? 3 : space >= 620 ? 2 : 1;
      final peek = albums.length > columns ? 32.0 : 0.0;
      final width = ((space - peek - (columns - 1) * 14) / columns).clamp(224.0, 440.0);
      return SizedBox(
        height: (width * .84).clamp(202.0, 315.0),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: inset),
          itemCount: albums.length,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final item = albums[index];
            final artist = (item['artist'] ?? '').toString();
            final title = (item['name'] ?? '').toString();
            final image = item['image']?.toString();
            return SizedBox(width: width, child: BrowseSpotlight(
              title: title, subtitle: artist,
              cover: AppleCover(artist: artist, name: title, isAlbum: true,
                placeholder: sleeveFallback(artist, title),
                fallbackUrl: image, size: width, radius: 0),
              onTap: () => openAlbumPage(context, artist: artist,
                album: title, artwork: image, player: widget.player,
                addonService: widget.addonService, addons: widget.addons,
                library: widget.library),
            ));
          },
        ),
      );
    });
  }

  Widget _unavailable() => _pageInset(Padding(
    padding: const EdgeInsets.symmetric(vertical: 42),
    child: Column(children: [
      Icon(error == null ? CupertinoIcons.music_albums : CupertinoIcons.wifi_slash,
        size: 46, color: Theme.of(context).colorScheme.mutedForeground),
      const SizedBox(height: 14),
      Text(error == null ? 'No new releases yet' : 'Couldn’t load new music',
        textAlign: TextAlign.center, style: const TextStyle(
          fontWeight: FontWeight.w700, fontSize: 21, letterSpacing: -.4)),
      const SizedBox(height: 16),
      OrchidAdaptiveControls.button(onPressed: loading ? null : _refresh,
        child: const Text('Try again')),
    ]),
  ));

  Widget _pageInset(Widget child) =>
      MediaQuery.sizeOf(context).width >= 850
          ? child
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: child,
            );

  @override
  Widget build(BuildContext context) => BrowseRefreshList(
    onRefresh: _refresh,
    padding: EdgeInsets.fromLTRB(
      MediaQuery.sizeOf(context).width >= 850 ? 28 : 0,
      22 + MediaQuery.paddingOf(context).top,
      MediaQuery.sizeOf(context).width >= 850 ? 30 : 0,
      MediaQuery.sizeOf(context).width >= 850
          ? 136 : 24 + OrchidStyle.iosDockClearance(context)),
    children: [
      widget.header,
      _pageInset(Row(children: [
        Expanded(child: Text(MediaQuery.sizeOf(context).width < 850 ? 'New' : 'Discover',
          style: OrchidStyle.heading.copyWith(
            fontSize: MediaQuery.sizeOf(context).width < 850 ? 37 : 32))),
        if (!OrchidStyle.isIOS && loading && home != null)
          const OrchidLoadingIndicator()
        else if (!OrchidStyle.isIOS && !loading)
          IconButton.ghost(onPressed: _refresh,
            icon: const Icon(LucideIcons.refreshCw, size: 19,
              semanticLabel: 'Refresh Discover')),
      ])),
      const SizedBox(height: 24),
      if (loading && home == null)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const OrchidLoadingIndicator(),
          const SizedBox(width: 8),
          const Text('Discovering music…').muted(),
        ]),
      if ((home == null && error != null) || (home != null &&
          _items('featuredAlbums').isEmpty && _items('charts').isEmpty &&
          _items('artists').isEmpty))
        _unavailable()
      else if (home != null) ...[
        if (error != null) _pageInset(const Text('Couldn’t refresh. Showing the previous releases.').muted()),
        if (_items('featuredAlbums').isNotEmpty) ...[
          _pageInset(const OrchidSectionHeader(title: 'Featured Albums')),
          _albums(),
          const SizedBox(height: 28),
        ],
        if (_items('charts').isNotEmpty) ...[
          _pageInset(const OrchidSectionHeader(title: 'Popular Right Now')),
          _tracks(),
        ],
        if (_items('artists').isNotEmpty) ...[
          const SizedBox(height: 28),
          _pageInset(const OrchidSectionHeader(title: 'Artists to Explore')),
          _artists(),
        ],
      ],
    ],
  );
}
