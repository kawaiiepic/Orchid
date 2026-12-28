import '../widgets/browse_spotlight.dart';
import '../widgets/mobile_catalog_header.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/player_service.dart';
import '../services/music_library.dart';
import '../services/music_catalog_service.dart';
import '../services/lyrics_service.dart';
import '../widgets/artist_artwork.dart';
import 'music_detail_pages.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/content_drawer.dart';
import '../widgets/track_duration.dart';
import '../widgets/orchid_style.dart';
import '../widgets/apple_cover.dart';
import '../widgets/orchid_detail_header.dart';
import '../widgets/orchid_hover_zoom.dart';

void showSongDetailDrawer(BuildContext context, {
  required PlayerService player,
  required AddonService addonService,
  required List<InstalledAddon> addons,
  MusicLibrary? library,
  required String title,
  required String artist,
  String? album,
  String? artworkUrl,
  DateTime? listenedAt,
  bool nowPlaying = false,
  TrackResult? track,
}) {
  showContentDrawer(context, musicDetail: true, paper: true, immersive: true, builder: (_) => SongDetailScreen(
    player:player, addonService:addonService, addons:addons,
    library:library, title:title, artist:artist, album:album,
    artworkUrl:artworkUrl, listenedAt:listenedAt,
    nowPlaying:nowPlaying, track:track,
  ));
}

/// Native song page. Last.fm records are metadata, not direct audio streams.
class SongDetailScreen extends StatefulWidget {
 final PlayerService player;
 final MusicLibrary? library;
 final AddonService addonService;
 final List<InstalledAddon> addons;
 final String title,artist;
 final String? album,artworkUrl;
 final DateTime? listenedAt;
 final bool nowPlaying;
 final TrackResult? track;
 const SongDetailScreen({super.key,required this.player,this.library,required this.addonService,
  required this.addons,required this.title,required this.artist,this.album,
  this.artworkUrl,this.listenedAt,this.nowPlaying=false,this.track});
 @override State<SongDetailScreen> createState()=>_SongDetailScreenState();
}
class _SongDetailScreenState extends State<SongDetailScreen>{
 bool searching=false;
 bool playing=false;
 bool get busy=>searching||playing;
 String? error;
 List<TrackResult> matches=[];
 late Future<ArtistCatalog> _artistCatalog;
 late Future<List<TrackResult>> _albumSongs;
 late Future<List<TrackResult>> _recommendations;
 late Future<LyricsResult?> _lyrics;
 final LyricsService _lyricsService = LyricsService();

 @override
 void initState() {
   super.initState();
   final catalog = MusicCatalogService.instance;
   _artistCatalog = catalog.artist(widget.artist);
   _albumSongs = widget.album?.trim().isNotEmpty == true
       ? catalog.album(widget.artist, widget.album!)
       : Future.value(<TrackResult>[]);
   _recommendations = _loadRecommendations();
   final lyricTrack = widget.track ?? TrackResult(
     id: '', title: widget.title, artist: widget.artist,
     album: widget.album, sourceId: 'song-detail',
     sourceName: 'Orchid',
   );
   _lyrics = _lyricsService.fetchFor(lyricTrack);
 }

 Future<List<TrackResult>> _loadRecommendations() async {
   final catalog = MusicCatalogService.instance;
   // Keep recommendations distinct from the artist and album sections.
   final genre = widget.track?.genres
       .where((value) => value.trim().isNotEmpty)
       .firstOrNull;
   try {
     final results = await catalog.searchTracks(
       genre ?? widget.artist,
     );
     final distinct = <String>{};
     return results.where((song) {
       if (norm(song.artist) == norm(widget.artist)) return false;
       return distinct.add('${norm(song.artist)}|${norm(song.title)}');
     }).take(12).toList();
   } catch (error) {
     debugPrint('[Orchid Song] Recommended unavailable: $error');
     return <TrackResult>[];
   }
 }

 Widget _section(String title, Widget child) => Padding(
   padding: const EdgeInsets.only(top: 30), child: Column(
     crossAxisAlignment: CrossAxisAlignment.stretch,
     children: [OrchidSectionHeader(title: title), child]));

 Widget _link(String text, VoidCallback? open, {bool accent = false}) => MouseRegion(
   cursor: open == null ? MouseCursor.defer : SystemMouseCursors.click,
   child: GestureDetector(
     behavior: HitTestBehavior.opaque,
     onTap: open,
     child: Text(text, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500,
       color: accent && open != null ? Theme.of(context).colorScheme.primary
           : Theme.of(context).colorScheme.mutedForeground))));

 /// Artist and album open their pages, followed by the song's details.
 Widget _details(bool centered) {
   final library = widget.library;
   final album = widget.album?.trim() ?? '';
   return Wrap(
     alignment: centered ? WrapAlignment.center : WrapAlignment.start,
     spacing: 6, runSpacing: 3,
     children: [
       _link(widget.artist, library == null ? null : () => openArtistPage(context,
         artist: widget.artist, player: widget.player,
         addonService: widget.addonService, addons: widget.addons,
         library: library), accent: true),
       if (album.isNotEmpty) ...[
         _link('·', null),
         _link(album, library == null ? null : () => openAlbumPage(context,
           artist: widget.artist, album: album,
           artwork: widget.artworkUrl ?? widget.track?.artworkUrl,
           player: widget.player, addonService: widget.addonService,
           addons: widget.addons, library: library)),
       ],
       if (displayedDuration != null) _link('· ${displayedDuration!}', null),
       if (widget.nowPlaying) _link('· Now playing', null),
     ]);
 }

 Widget _trackRows(List<TrackResult> tracks) => Column(
   children: [
     for (final track in tracks)
       Padding(
         padding: const EdgeInsets.only(bottom: 4),
         child: OrchidHoverSurface(
           child: MouseRegion(
             cursor: SystemMouseCursors.click,
             child: GestureDetector(
               behavior: HitTestBehavior.opaque,
               onTap: () => play(track),
               child: Padding(
                 padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                 child: Row(children: [
                   DownloadCover.track(widget.addonService.downloads, track, fallback: AppleCover(
                     artist: track.artist,
                     name: track.title,
                     placeholder: sleeveFallback(track.artist, track.title, track.album),
                     album: track.album,
                     fallbackUrl: track.artworkUrl,
                     size: 44,
                     radius: 7,
                     zoomOnHover: false,
                   )),
                   const SizedBox(width: 12),
                   Expanded(child: Column(
                     crossAxisAlignment: CrossAxisAlignment.start,
                     children: [
                       Text(track.title, maxLines: 1,
                         overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
                       const SizedBox(height: 2),
                       Text(track.artist, maxLines: 1,
                         overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)),
                     ],
                   )),
                   DownloadStatus.track(widget.addonService.downloads, track),
                   if (trackDurationLabel(track.duration) != null)
                     Text(trackDurationLabel(track.duration)!).small().muted(),
                   const SizedBox(width: 10),
                   IconButton.ghost(
                     onPressed: () => widget.player.addToQueue(track),
                     icon: Icon(LucideIcons.listPlus, size: 17, semanticLabel: 'Add ${track.title} to queue',
                       color: Theme.of(context).colorScheme.mutedForeground),
                   ),
                 ]),
               ),
             ),
           ),
         ),
       ),
   ],
 );

 Widget _artistDiscovery() => FutureBuilder<ArtistCatalog>(
   future: _artistCatalog,
   builder: (context, snapshot) {
     final catalog = snapshot.data;
     if (catalog == null) return const SizedBox.shrink();
     final album = norm(widget.album ?? '');
     final popular = catalog.songs.where((song) =>
       !(norm(song.artist) == norm(widget.artist) &&
         norm(song.title) == norm(widget.title)) &&
       (album.isEmpty || norm(song.album ?? '') != album)
     ).take(8).toList();
     final related = catalog.similarArtists
         .where((name) => norm(name) != norm(widget.artist))
         .take(12).toList();
     if (popular.isEmpty && related.isEmpty) return const SizedBox.shrink();
     return Column(
       crossAxisAlignment: CrossAxisAlignment.start,
       children: [
         if (popular.isNotEmpty) ...[
           _section('More By ${widget.artist}', _trackRows(popular)),
         ],
         if (related.isNotEmpty) ...[
           _section('Similar Artists', SingleChildScrollView(
             scrollDirection: Axis.horizontal,
             child: Row(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 for (final name in related)
                   Padding(
                     padding: const EdgeInsets.only(right: 20),
                     child: SizedBox(
                       width: 128,
                       child: MouseRegion(
                         cursor: SystemMouseCursors.click,
                         child: GestureDetector(
                           behavior: HitTestBehavior.opaque,
                           onTap: widget.library == null ? null : () =>
                             openArtistPage(context,
                               artist: name,
                               player: widget.player,
                               addonService: widget.addonService,
                               addons: widget.addons,
                               library: widget.library!),
                           child: Column(children: [
                             ArtistArtwork(
                               artist: name, size: 118, radius: 59),
                             const SizedBox(height: 8),
                             Text(name, maxLines: 2,
                               textAlign: TextAlign.center,
                               overflow: TextOverflow.ellipsis).semiBold(),
                           ]),
                         ),
                       ),
                     ),
                   ),
               ],
             ),
           )),
         ],
       ],
     );
   },
 );

 Widget _albumDiscovery() => FutureBuilder<List<TrackResult>>(
   future: _albumSongs,
   builder: (context, snapshot) {
     final songs = (snapshot.data ?? <TrackResult>[])
         .where((song) => norm(song.title) != norm(widget.title))
         .toList();
     if (songs.isEmpty) return const SizedBox.shrink();
     return _section('Songs From ${widget.album}', _trackRows(songs));
   },
 );

 Widget _recommendedSection() => FutureBuilder<List<TrackResult>>(
   future: _recommendations,
   builder: (context, snapshot) {
     final songs = snapshot.data ?? <TrackResult>[];
     if (songs.isEmpty) return const SizedBox.shrink();
     return _section('You Might Also Like', _trackRows(songs));
   },
 );

 Widget _lyricsSection() => FutureBuilder<LyricsResult?>(
   future: _lyrics,
   builder: (context, snapshot) {
     final result = snapshot.data;
     if (result == null || !result.hasAny) return const SizedBox.shrink();
     final lines = result.displayText.trim().split('\n')
         .where((line) => line.trim().isNotEmpty).take(6).toList();
     if (lines.isEmpty) return const SizedBox.shrink();
     return _section('Lyrics', Column(
       crossAxisAlignment: CrossAxisAlignment.start,
       children: [
         for (final line in lines)
           Padding(
             padding: const EdgeInsets.only(bottom: 7),
             child: Text(line, style: const TextStyle(
               fontSize: 23, letterSpacing: -.4,
               fontWeight: FontWeight.w700, height: 1.25)),
           ),
         const SizedBox(height: 4),
         Text('Via ${result.providerLabel}').small().muted(),
       ],
     ));
   },
 );
 String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ').trim();
 Future<void> find() async{
  if(busy)return;
  setState((){searching=true;error=null;});
  try{
   final results=await widget.addonService.search(widget.addons,
    '${widget.artist} ${widget.title}').timeout(const Duration(seconds:25));
   final exact=results.where((t)=>norm(t.title)==norm(widget.title)&&
    norm(t.artist)==norm(widget.artist)).toList();
   if(!mounted)return;
   setState((){
    matches=exact.isNotEmpty?exact:results;
    if(matches.isEmpty)error='No matching playback sources found.';
   });
  }catch(e){if(mounted)setState(()=>error='Search failed: $e');}
  finally{if(mounted)setState(()=>searching=false);}
 }
 Future<void> play(TrackResult t) async{
  if(busy)return;
  setState((){playing=true;error=null;});
  try{
   widget.player.setAddons(widget.addons);
   await widget.player.playTrack(t);
  }catch(e){if(mounted)setState(()=>error='Playback failed: $e');}
  finally{if(mounted)setState(()=>playing=false);}
 }
 Future<void> playFirst() async{
  if(widget.track!=null){await play(widget.track!);return;}
  if(matches.isEmpty)await find();
  if(mounted&&matches.isNotEmpty)await play(matches.first);
 }
 Future<void> queueFirst() async {
  if (busy) return;
  if (widget.track != null) {
    widget.player.addToQueue(widget.track!);
    return;
  }
  if (matches.isEmpty) await find();
  if (mounted && matches.isNotEmpty) {
    widget.player.addToQueue(matches.first);
  }
 }

 String? get displayedDuration {
  final direct = trackDurationLabel(widget.track?.duration);
  if (direct != null) return direct;
  for (final result in matches) {
    final seconds = trackDurationLabel(result.duration);
    if (seconds != null) return seconds;
  }
  return null;
 }

 SavedSong get savedSong => SavedSong(widget.title,widget.artist,
    album:widget.album,artwork:widget.artworkUrl,
    duration:widget.track?.duration);

 Widget _libraryActions() {
  final library=widget.library;
  if(library==null)return const SizedBox.shrink();
  final t=widget.track ?? TrackResult(
    id:savedSong.key,
    title:widget.title,
    artist:widget.artist,
    album:widget.album,
    artworkUrl:widget.artworkUrl,
    sourceId:'orchid-library',
    sourceName:'Library',
  );
  return SongContextMenu(
    track:t,
    player:widget.player,
    library:library,
    addonService:widget.addonService,
    addons:widget.addons,
    showViewSong:false,
    showMenuButton:false,
    openOnTap:true,
    child:CatalogGlassAction(CupertinoIcons.ellipsis, 'More options', null,
      passive: true, size: MediaQuery.sizeOf(context).width < 600 ? 50 : 40),
  );
 }

 String _listenedLabel(DateTime date) {
   const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
   return '${months[date.month - 1]} ${date.day}, ${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
 }

 Widget artwork() => DownloadCover(widget.addonService.downloads, savedSong,
   size: 340, radius: 12, fallback: AppleCover(
   artist: widget.artist,
   name: widget.title,
   placeholder: sleeveFallback(widget.artist, widget.title, widget.album),
   fallbackUrl: widget.artworkUrl ?? widget.track?.artworkUrl,
   size: 148,
   radius: 12,
   zoomOnHover: false,
 ));

 @override
 Widget build(BuildContext context) {
   final mobile = MediaQuery.sizeOf(context).width < 600;
   final page = ListView(
     padding: MediaQuery.sizeOf(context).width < 600
       ? EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 60, 18,
           OrchidStyle.iosDockClearance(context) + 20)
       : EdgeInsets.fromLTRB(36, 66, 36, OrchidStyle.playerClearance(context) + 28),
     children:[
       OrchidDetailHeader(
         eyebrow: 'Song',
         title: widget.title,
         subtitle: [
           widget.artist,
           if (widget.album?.trim().isNotEmpty == true) widget.album!,
           if (displayedDuration != null) displayedDuration!,
           if (widget.nowPlaying) 'Now playing',
         ].join(' · '),
         subtitleContent: _details(mobile),
         artwork: artwork(),
         actions: mobile ? Column(children: [
           Row(mainAxisAlignment: MainAxisAlignment.center, children: [
             CatalogGlassAction(LucideIcons.listPlus, 'Add to queue', busy ? null : queueFirst),
             const SizedBox(width: 12),
             Flexible(child: CatalogPlayButton(play: busy ? null : playFirst)),
             if (widget.library != null) ...[const SizedBox(width: 12), _libraryActions()],
           ]),
           if (playing) const Text('Starting…'),
           DownloadStatus(widget.addonService.downloads, savedSong),
         ]) : Row(children: [
           CatalogGlassAction(LucideIcons.listPlus, 'Add to queue',
             busy ? null : queueFirst, size: 40),
           const SizedBox(width: 10),
           CatalogPlayButton(play: busy ? null : playFirst),
           if (widget.library != null) ...[const SizedBox(width: 10), _libraryActions()],
           if (playing) const Padding(padding: EdgeInsets.only(left: 12),
             child: Text('Starting…')),
           const SizedBox(width: 10),
           DownloadStatus(widget.addonService.downloads, savedSong),
         ]),
       ),
       if (widget.listenedAt != null) ...[
         _section('About', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Last listened').small().muted(),
           const SizedBox(height: 5),
           Text(_listenedLabel(widget.listenedAt!.toLocal())).semiBold(),
         ])),
       ],
       _lyricsSection(),
       _albumDiscovery(),
       _artistDiscovery(),
       _recommendedSection(),
       const SizedBox(height: 28),
       const OrchidSectionHeader(
         title:'Playback Sources',
         subtitle:'Other versions and providers for this song',
       ),
       Align(alignment: Alignment.centerLeft, child: OrchidAdaptiveControls.button(
         onPressed:busy?null:find,
         child:Text(searching?'Finding versions…':'Find available versions'),
       )),
       if(error!=null)...[
         const SizedBox(height:12),
         Text(error!).small().muted(),
       ],
       if(matches.isNotEmpty)...[
         const SizedBox(height:12),
         ...matches.take(12).map((t)=>Padding(
           padding:const EdgeInsets.only(bottom:7),
           child:OrchidHoverSurface(
             child:Row(children:[
               Expanded(child:Button(
                 style:const ButtonStyle.ghost(),
                 onPressed:busy?null:()=>play(t),
                 child:Padding(
                   padding:const EdgeInsets.all(12),
                   child:Column(
                     crossAxisAlignment:CrossAxisAlignment.start,
                     children:[
                       Text(t.title,maxLines:1,
                         overflow:TextOverflow.ellipsis).semiBold(),
                       const SizedBox(height:4),
                       Text('${t.artist} · ${t.sourceName}')
                         .small().muted(),
                     ],
                   ),
                 ),
               )),
               if(trackDurationLabel(t.duration)!=null)
                 Text(trackDurationLabel(t.duration)!).small().muted(),
               IconButton.ghost(
                 onPressed:()=>widget.player.addToQueue(t),
                 icon:const Icon(LucideIcons.listMusic,size:18),
               ),
             ]),
           ),
         )),
       ],
     ],
   );
   return AlbumPaper(artwork: widget.artworkUrl ?? widget.track?.artworkUrl, child: page);
 }
}
