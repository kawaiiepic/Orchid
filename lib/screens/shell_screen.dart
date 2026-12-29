import '../widgets/download_list.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../widgets/feature_artwork.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/lyrics_appearance.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../services/discord_presence.dart';
import '../services/orchid_connect.dart';
import '../services/orchid_audio_handler.dart';
import '../services/music_library.dart';
import 'library_screen.dart';
import 'replay_screen.dart';
import 'radio_screen.dart';
import 'mix_builder_screen.dart';
import 'all_time_top_songs_screen.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/mobile_music_dock.dart';
import '../widgets/mobile_section_navigation.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import '../widgets/desktop_sidebar.dart';
import '../widgets/desktop_side_panel.dart';
import '../widgets/shell_scope.dart';
import 'full_player_screen.dart';
import '../widgets/orchid_style.dart';
import '../widgets/content_drawer.dart';
import 'orchid_home_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'discover_screen.dart';
import 'settings_screen.dart';

class ShellScreen extends StatefulWidget {
 const ShellScreen({super.key});
 @override State<ShellScreen> createState()=>_ShellScreenState();
}
class _MusicDetailObserver extends NavigatorObserver {
 final top = ValueNotifier<String?>(null);

 @override
 void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
  top.value = topRoute.settings.name;
 }
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver{
 final _detailObserver = _MusicDetailObserver();
 int _libraryRootRevision = 0;
 final _addonService=AddonService();
 final _account=OrchidAccount();
 final _library=MusicLibrary();
 final _contentRevision=ValueNotifier<int>(0);
 final _homeScroll=ScrollController();
 /// Each tab's page takes its controller from here, so that tapping the open
 /// tab again can bring it back to the top.
 final _tabScrolls=<int,ScrollController>{
  for(final page in [1,2,3,6]) page:ScrollController(),
 };
 Widget _scrollsToTop(int page,Widget child)=>
  PrimaryScrollController(controller:_tabScrolls[page]!,child:child);
 String? _lastPlaybackError;
 String? _libraryUser;
 String? _addonsUser;
 String? _playbackAccount;
 late final PlayerService _player;
 late final OrchidDiscordPresence _discord;
 late final OrchidConnect _connect;
 StreamSubscription<Duration>? _positionSubscription;
 Key? selected=const ValueKey(0);
 final Set<int> _initializedTabs={0};
 bool _iosDockCollapsed=false;
 double _verticalScrollAccum=0;
 /// Set when a tap opens the dock, so a list that is still coasting cannot
 /// fold it again. The next scroll clears it.
 bool _dockHeldOpen=false;
 bool _onContentScroll(ScrollNotification notification) {
  if (_isDesktopLayout(context) || notification.metrics.axis != Axis.vertical ||
      notification.depth != 0) {
   return false;
  }
  if (notification is ScrollStartNotification) _dockHeldOpen=false;
  if (notification is! ScrollUpdateNotification) return false;
  final offset = notification.metrics.pixels;
  if (offset <= 2) {
   _verticalScrollAccum=0;
   if (_iosDockCollapsed) setState(()=>_iosDockCollapsed=false);
   return false;
  }
  if (_dockHeldOpen) return false;
  final delta = notification.scrollDelta ?? 0;
  if (_iosDockCollapsed ? delta >= 0 : delta <= 0) {
   _verticalScrollAccum = 0;
   return false;
  }
  _verticalScrollAccum += delta.abs();
  if (_verticalScrollAccum > 36) {
   _verticalScrollAccum = 0;
   setState(() => _iosDockCollapsed = !_iosDockCollapsed);
  }
  return false;
 }
 String? _selectedPlaylistId;
 DesktopPanel? _panel;
 String _librarySection='Recently Added';
 void _selectLibrarySection(String section) {
  _librarySection=section;
  _libraryRequest++;
  _selectTab(2);
 }
 int _libraryRequest=0;
 void _selectPlaylist(String? id) {
  if (!_isDesktopLayout(context) && id != null) {
   _pushMobile((_)=>LibraryScreen(
     location:(section:'Playlists',playlist:id,folder:null,artist:null,album:null),
     header:const SizedBox.shrink(),library:_library,account:_account,player:_player,
     addonService:_addonService,addons:_addons,openExplore:()=>_selectTab(3),
   ),name:orchidAlbumRoute);
   return;
  }
  orchidContentNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  setState(() {
   _selectedPlaylistId = id;
   selected = const ValueKey(4);
   _initializedTabs.add(4);
   _verticalScrollAccum = 0;
   _iosDockCollapsed = false;
   _dockHeldOpen = true;
  });
  _contentRevision.value++;
 }
 void _selectTab(int index) {
  final nav=orchidContentNavigatorKey.currentState;
  final reselected=selected==ValueKey(index) &&
      !_iosDockCollapsed && !(nav?.canPop() ?? false);
  nav?.popUntil((route) => route.isFirst);
  final scroll=index==0 ? _homeScroll : _tabScrolls[index];
  final toTop=reselected && scroll!=null && scroll.hasClients;
  if(toTop) {
   for(final position in scroll.positions) {
    position.animateTo(0, duration:const Duration(milliseconds:300),
        curve:Curves.easeOutCubic);
   }
  }
  setState(() {
   if (index == 2 && !toTop && selected == const ValueKey(2) && !_isDesktopLayout(context)) {
    _libraryRootRevision++;
   }
   selected=ValueKey(index);
   if (index == 4) _selectedPlaylistId = null;
   _initializedTabs.add(index);
   _verticalScrollAccum=0;
   _iosDockCollapsed=false;
   _dockHeldOpen=true;
  });
  _contentRevision.value++;
 }
 List<InstalledAddon> _addons=[];
 int _trackGeneration=0;
 bool _scrobbled=false;
 int _startedAt=0;
 int _maxPositionSeconds=0;
 @override void initState(){
  super.initState();
  WidgetsBinding.instance.addObserver(this);
  _library.configure(_account);
  _addonService.configure(_account);
  _player=PlayerService(addonService:_addonService);
  _discord=OrchidDiscordPresence(_player);
  _connect=OrchidConnect(_account,_player);
  OrchidConnect.active=_connect;
  unawaited(_connect.start());
  OrchidBackgroundAudio.attach(_player);
  _player.addListener(_trackChanged);
  _positionSubscription=_player.player.positionStream.listen(_positionChanged);
  LyricsAppearance.instance.load();
  _account.addListener(_accountChanged);
  _account.restore();
 }
 Future<void> _loadAddons() async{
  final requestedUser=_addonsUser;
  if(requestedUser==null)return;
  try{
   final list=await _addonService.load();
   if(!mounted || !_account.signedIn || requestedUser!=_addonsUser)return;
   setState(()=>_addons=list);_player.setAddons(list);
   _contentRevision.value++;
  }catch(e){debugPrint('Error loading addons: $e');}
 }
 void _accountChanged(){
  if (_playbackAccount != null && _playbackAccount != _account.downloadAccount) {
   _player.clearSession();
  }
  _playbackAccount = _account.downloadAccount;
  unawaited(_addonService.downloads.select(_playbackAccount));
  final user=_account.signedIn ? (_account.email ?? _account.username) : null;
  if(user!=_libraryUser){
   _libraryUser=user;
   _library.setAccount(user);
  }
  if(user!=_addonsUser){
   _addonsUser=user;
   _addonService.reset();
   _addons=[];
   _player.setAddons([]);
   if(user!=null)_loadAddons();
  }
  if(mounted) {
   setState((){});
   _contentRevision.value++;
  }
 }
 @override
 void didChangeAppLifecycleState(AppLifecycleState state) {
  if (state != AppLifecycleState.resumed || _account.loading) return;
  if (_account.signedIn) {
   unawaited(_account.flushPendingListens());
  } else if (_account.hasStoredSession) {
   unawaited(_account.retryRestore());
  }
 }
 void _trackChanged(){
  final failure=_player.error;
  if(failure!=null && failure!=_lastPlaybackError && mounted && _account.signedIn) {
   final title = _player.current?.title;
   showToast(context:context, location:ToastLocation.topCenter,
     builder:(context, overlay) => Card(child:ConstrainedBox(
       constraints: const BoxConstraints(maxWidth: 420),
       child: Padding(padding: const EdgeInsets.all(14),
         child: Column(mainAxisSize: MainAxisSize.min,
           crossAxisAlignment: CrossAxisAlignment.start, children: [
             Text(title == null ? 'Could not play song' : 'Could not play “$title”',
               maxLines: 2, overflow: TextOverflow.ellipsis).semiBold(),
             const SizedBox(height: 4),
             Text(failure),
           ])))));
  }
  _lastPlaybackError=failure;
  // A selected or restored song is not a listen until audio actually starts.
  if (_player.resolving || failure != null || !_player.player.playing) return;
  if(_trackGeneration==_player.lyricsGeneration)return;
  _trackGeneration=_player.lyricsGeneration;
  _scrobbled=false;_maxPositionSeconds=0;
  _startedAt=DateTime.now().millisecondsSinceEpoch~/1000;
  final track=_player.current;
  if(track!=null){
   _library.recordPlay(SavedSong(track.title,track.artist,
    album:track.album,artwork:track.artworkUrl,duration:track.duration));
   // Once playback starts, publish the currently playing track.
   void send() async{
    if(!_player.player.playing||!_account.lastfmConnected)return;
    await _account.nowPlaying(artist:track.artist,title:track.title,album:track.album,
      duration:_player.player.duration?.inSeconds??track.duration);
   }
   Future<void>.delayed(const Duration(seconds:2),(){
    if(mounted&&_player.current==track)send();
   });
  }
 }
 void _positionChanged(Duration position){
  final track=_player.current;
  if(_trackGeneration!=_player.lyricsGeneration)_trackChanged();
  if(track==null||_scrobbled||_player.resolving||_player.error!=null||!_player.player.playing)return;
  final total=_player.player.duration?.inSeconds??track.duration;
  if(total==null||total<=30)return;
  // Position cannot go backwards on a seek; require reasonable elapsed listening
  // time as well as a playback threshold.
  final seconds=position.inSeconds;
  if(seconds>_maxPositionSeconds)_maxPositionSeconds=seconds;
  final threshold=(total/2).ceil().clamp(1,240);
  final elapsed=DateTime.now().millisecondsSinceEpoch~/1000-_startedAt;
  if(_maxPositionSeconds>=threshold&&elapsed>=threshold){
   _scrobbled=true;
   // Record Orchid listening independently of Last.fm. The event ID is
   // stable across retries, so the backend cannot double-count a listen.
   final eventId='${_startedAt}_${_trackGeneration}_${track.id.hashCode.abs()}';
   _account.recordListen(
    eventId:eventId,title:track.title,artist:track.artist,
    album:track.album,artwork:track.artworkUrl,songId:track.id,
    startedAt:_startedAt,duration:total,genres:track.genres,
   ).catchError((Object error) {
    debugPrint('[Orchid History] Could not save listen: $error');
   });
   if(_account.lastfmConnected) {
    _account.scrobble(artist:track.artist,title:track.title,album:track.album,
     duration:total,timestamp:_startedAt);
   }
  }
 }
 @override void dispose(){
  WidgetsBinding.instance.removeObserver(this);
  _positionSubscription?.cancel();_player.removeListener(_trackChanged);
  _homeScroll.dispose();
  for(final scroll in _tabScrolls.values) {
   scroll.dispose();
  }
  _contentRevision.dispose();
  _detailObserver.top.dispose();
  OrchidBackgroundAudio.detach();
  _discord.dispose();
  if(identical(OrchidConnect.active,_connect))OrchidConnect.active=null;
  _connect.dispose();_player.dispose();_library.dispose();_account.removeListener(_accountChanged);_account.dispose();super.dispose();
 }
 void _openProfile()=>_openSettings();

 void _pushMobile(WidgetBuilder builder,{String? name}) {
  final overlay=orchidContentNavigatorKey.currentState?.overlay;
  if(overlay==null)return;
  pushMobileSection(overlay.context,(_)=>ValueListenableBuilder<int>(
   valueListenable:_contentRevision,builder:(context,_,child)=>builder(context)),name:name);
 }
 void _openSettings(){
  if(_isDesktopLayout(context)){_selectTab(9);return;}
  _pushMobile((context)=>_settings(true,()=>Navigator.of(context).maybePop()));
 }
 SettingsScreen _settings(bool active,VoidCallback back)=>SettingsScreen(
   account:_account,addonService:_addonService,addons:_addons,
   active:active,discord:_discord,onBack:back,
   onAddonsChanged:(list) {
    if(!mounted)return;
    setState(()=>_addons=list);
    _contentRevision.value++;
    _player.setAddons(list);
   },
 );
 void _openFeature(int index){
  if(_isDesktopLayout(context)){_selectTab(index);return;}
  _pushMobile((_)=>MobileSectionNavigation(child:_feature(index)));
 }
 Widget _feature(int index)=>switch(index){
   5=>ReplayScreen(account:_account,downloads:_addonService.downloads),
   7=>MixBuilderScreen(player:_player,library:_library,addons:_addons),
   8=>AllTimeTopSongsScreen(account:_account,player:_player,addons:_addons),
   _=>throw ArgumentError.value(index),
 };

 Widget _iosFloatingDock(int page) => Positioned(
  left: 0, right: 0, bottom: 0,
  child: ListenableBuilder(
   listenable: Listenable.merge([_player, _detailObserver.top]),
   builder: (context, _) {
    final hasTrack = _player.current != null;
    final route = _detailObserver.top.value;
    final detail = route == orchidMusicDetailRoute || route == orchidAlbumRoute;
    final compact = hasTrack && (detail || _iosDockCollapsed ||
      (page == 4 && _selectedPlaylistId != null));
    final light = OrchidStyle.isPaper(context) && route != orchidMusicDetailRoute;
    final tint = light ? OrchidStyle.libraryPaper : OrchidStyle.darkSurface;
    return Stack(children: [
     Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [tint.withValues(alpha: 0), tint.withValues(alpha: .27), tint.withValues(alpha: .77)],
        stops: const [0, .55, 1]),
     )))),
     Padding(padding: EdgeInsets.fromLTRB(12, 18, 12, (MediaQuery.viewPaddingOf(context).bottom * .62).clamp(10.0, 36.0)),
     child: AnimatedSize(
     duration: const Duration(milliseconds: 260),
     curve: Curves.easeInOutCubic,
     alignment: Alignment.bottomCenter,
     child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) => Stack(
       alignment: Alignment.bottomCenter,
       children: [
        for (final child in previous) IgnorePointer(child: ExcludeSemantics(child: child)),
        if (current != null) current,
       ],
      ),
      child: MobileMusicDock(
       key: ValueKey(compact),
       page: page,
       compact: compact,
       light: light,
       onSelect: _selectTab,
       onCompactLeading: () {
        if (page == 4 && !detail) {
         _selectTab(0);
         return;
        }
        if (detail) orchidContentNavigatorKey.currentState?.popUntil((r) => r.isFirst);
        setState(() {
         _iosDockCollapsed = false;
         _verticalScrollAccum = 0;
         _dockHeldOpen = true;
        });
       },
       player: hasTrack ? IOSMiniPlayer(
        player: _player, library: _library, compact: compact, light: light) : null,
      ),
     ),
    )),
    ]);
   },
  ),
 );
 Widget _mobileHomeHeader()=>const Padding(
  padding:EdgeInsets.only(bottom:14),child:SafeArea(bottom:false,child:RootHeader('Home')));

  bool _isDesktopLayout(BuildContext context) =>
    (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.android)) &&
    MediaQuery.sizeOf(context).width >= 850;

  Widget _buildBrowsing(bool desktop) {
  final page=(selected as ValueKey<int>?)?.value??0;
  final pages = NotificationListener<ScrollNotification>(
    onNotification:_onContentScroll,
    child:IndexedStack(
      index:page.clamp(0,9),
      children:[
     OrchidHomeScreen(
      header:desktop ? const Padding(
        padding:EdgeInsets.only(bottom:14),child:RootHeader('Home')) : _mobileHomeHeader(),
      player:_player,addonService:_addonService,addons:_addons,account:_account,
      openExplore:()=>_selectTab(3),
      openProfile:_openProfile,
      openPlaylist:_selectPlaylist,
      scrollController:_homeScroll,
      openMixBuilder:()=>_openFeature(7),
      openRadio:()=>_selectTab(6),
      openTopSongs:()=>_openFeature(8),
      openReplay:()=>_openFeature(5),
      // Mix cards remain playable, but their old detail page is gone.
      library:_library,
     ),
     if(_initializedTabs.contains(1))
      _scrollsToTop(1,SearchScreen(header:const SizedBox.shrink(),addonService:_addonService,player:_player,addons:_addons,library:_library,account:_account))
     else const SizedBox.shrink(),
     if(_initializedTabs.contains(2)) _scrollsToTop(2,LibraryScreen(
      key:ValueKey(_libraryRootRevision), active:page==2,
      header:const SizedBox.shrink(),
      library:_library,
      account:_account,
      player:_player,
      addonService:_addonService,
      addons:_addons,
      openExplore:()=>_selectTab(1),
      section:desktop ? _librarySection : null,
      sectionRequest:_libraryRequest,
      onSectionChanged:_selectLibrarySection,
      openProfile:_openProfile,
     )) else const SizedBox.shrink(),
     if(_initializedTabs.contains(3)) _scrollsToTop(3,DiscoverScreen(
       header:const SizedBox.shrink(),
       account:_account,player:_player,addonService:_addonService,
       addons:_addons,library:_library,
     )) else const SizedBox.shrink(),
     if(_initializedTabs.contains(4)) LibraryScreen(
       active:page==4,
       header:const SizedBox.shrink(),
       library:_library,account:_account,player:_player,
       addonService:_addonService,addons:_addons,
       openExplore:()=>_selectTab(3),
       playlistsOnly:true,
       selectedPlaylistId:_selectedPlaylistId,
       onPlaylistSelected: (id) {
         if (!desktop && id == null) {
           _selectTab(0);
         } else {
           _selectPlaylist(id);
         }
       },
     ) else const SizedBox.shrink(),
     if(_initializedTabs.contains(5))
      _feature(5)
     else const SizedBox.shrink(),
     if(_initializedTabs.contains(6))
      _scrollsToTop(6,RadioScreen(account:_account,player:_player,addons:_addons))
     else const SizedBox.shrink(),
     if(_initializedTabs.contains(7))
      _feature(7)
     else const SizedBox.shrink(),
     if(_initializedTabs.contains(8))
      _feature(8)
     else const SizedBox.shrink(),
     if(_initializedTabs.contains(9))
      _settings(page==9,()=>_selectTab(0))
     else const SizedBox.shrink(),

      ],
    ),
  );
  // Opaque on every layout: the Cupertino route paints a dimming barrier
  // behind its page, which would tint a transparent one grey.
  return OrchidMusicSurface(child: pages);
  }

 @override Widget build(BuildContext context){
  if(_account.loading){
   return Scaffold(child:OrchidMusicSurface(child:Center(child:Column(
    mainAxisSize:MainAxisSize.min,children:[
      Image.asset('assets/branding/orchid_icon.png',width:82,height:82),
      const SizedBox(height:24),const OrchidLoadingIndicator(),
    ],
   ))));
  }
  if(!_account.signedIn){
   if(_account.hasStoredSession){
    return ListenableBuilder(listenable:_addonService.downloads,builder:(context,_) {
     if(_addonService.downloads.songs.isNotEmpty || _player.current?.sourceId == 'orchid-download'){
      return Scaffold(child:OrchidMusicSurface(child:SafeArea(child:Column(children:[
       Expanded(child:ListView(padding:const EdgeInsets.all(18),children:[
        const MusicFeatureHeader(art:FeatureArt.mix,title:'Downloaded',label:'Offline listening'),
        const SizedBox(height:18),
        const Text('Your saved songs are available offline.').muted(),
        const SizedBox(height:14),
        Wrap(spacing:10,runSpacing:8,children:[
         OrchidAdaptiveControls.button(prominent:true,onPressed:_account.retryRestore,child:const Text('Reconnect')),
         OrchidAdaptiveControls.button(onPressed:_account.clearSavedSession,child:const Text('Sign out')),
        ]),
        const SizedBox(height:22),
        ListenableBuilder(listenable:_player,builder:(context,_) =>
          _player.error == null ? const SizedBox.shrink() : Text(_player.error!)),
        DownloadList(player:_player),
       ])),
       MiniPlayerBar(player:_player),
      ]))));
     }
     return Scaffold(child:OrchidMusicSurface(child:SafeArea(
       child:Center(child:SingleChildScrollView(
        padding:const EdgeInsets.all(24),
        child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:380),
         child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           Center(child:Image.asset('assets/branding/orchid_icon.png',width:80,height:80)),
           const SizedBox(height:22),
           const Text('Can’t connect to Orchid',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.w700,letterSpacing:-.65)),
           const SizedBox(height:10),
           const Text('Your sign-in is saved. Check your connection and try again.',textAlign:TextAlign.center).muted(),
           const SizedBox(height:24),
           OrchidAdaptiveControls.button(prominent:true,onPressed:_account.retryRestore,child:const Text('Retry connection')),
           const SizedBox(height:10),
           OrchidAdaptiveControls.button(onPressed:_account.clearSavedSession,child:const Text('Use another account')),
         ])),
       )),
     )));
    });
   }
   return Scaffold(child:OrchidMusicSurface(child:SafeArea(child:ProfileScreen(account:_account))));
  }
  final page=(selected as ValueKey<int>?)?.value??0;
  final desktop=_isDesktopLayout(context);
  // Every compact layout uses the same floating Liquid Glass dock.

  final browsing = Navigator(
    key: orchidContentNavigatorKey,
    observers: [_detailObserver],
    onGenerateRoute: (_) => CupertinoPageRoute<void>(
      builder: (_) => ListenableBuilder(
        listenable: _contentRevision,
        builder: (routeContext, __) =>
          _buildBrowsing(_isDesktopLayout(routeContext)),
      ),
    ),
  );

  if(desktop){
    return ShellScope(account:_account,openSettings:_openSettings,child:Scaffold(
      child:LayoutBuilder(builder:(context,bounds) {
        final panel=_panel;
        final panelWidth=panel==null ? 0.0 : DesktopSidePanel.width;
        // Narrow windows let the panel cover the page rather than squeeze it.
        final beside=bounds.maxWidth-DesktopSidebar.width-panelWidth>=620;
        return Container(
        color: Theme.of(context).colorScheme.background,
        child:Stack(children:[
          // Keep the scrollable content behind the floating player so
          // Liquid Glass can sample actual artwork and rows, not empty space.
          Positioned.fill(
            left:DesktopSidebar.width,right:beside ? panelWidth : 0,
            child:browsing,
          ),
          Positioned(
            left:0,top:0,bottom:0,
            child:DesktopSidebar(
            selectedTab:page,
            library:_library,
            downloads:_addonService.downloads,
            accountName:_account.username ?? _account.email ?? 'Account',
            avatarUrl:_account.avatarUrl,
            onHome:()=>_selectTab(0),
            onSearch:()=>_selectTab(1),
            onDiscover:()=>_selectTab(3),
            onPlaylists:()=>_selectTab(4),
            selectedPlaylistId:_selectedPlaylistId,
            onPlaylistSelected:_selectPlaylist,
            librarySection:_librarySection,
            onLibrarySection:_selectLibrarySection,
            onReplay:()=>_openFeature(5),
            onRadio:()=>_selectTab(6),
            onSettings:_openSettings,
          ),
          ),
          if(panel!=null) Positioned(
            right:0,top:0,bottom:0,width:panelWidth,
            child:DesktopSidePanel(panel:panel,player:_player,library:_library,
              addons:_addons,onClose:()=>setState(()=>_panel=null),
              onExpand:()=>showFullScreenPlayer(context,
                (_)=>FullPlayerScreen(player:_player,library:_library))),
          ),
          Positioned(
            left:DesktopSidebar.width+20,right:20+panelWidth,bottom:16,
            child:Center(
              heightFactor:1,
              child:ConstrainedBox(
                constraints:const BoxConstraints(maxWidth:820),
                child:DesktopPlayerBar(player:_player,library:_library,addons:_addons,
                  panel:panel,onPanel:(next)=>setState(()=>_panel=_panel==next ? null : next)),
              ),
            ),
          ),
        ]),
      );}),
    ));
  }

  final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
  return ShellScope(account:_account,openSettings:_openSettings,child:Scaffold(
   resizeToAvoidBottomInset: false,
   child:Container(
    color: Theme.of(context).colorScheme.background,
    child:Stack(children:[
     // Keep content scrollable above the keyboard, but let scrollables
     // paint behind the system bottom inset and the floating dock.
     Positioned.fill(
       bottom: keyboardInset,
       child: MediaQuery.removePadding(
         context: context,
         removeBottom: true,
         child: NavigatorPopHandler<Object?>(
           onPopWithResult: (_) => orchidContentNavigatorKey.currentState?.maybePop(),
           child: browsing,
         ),
       ),
     ),
     if (keyboardInset == 0) _iosFloatingDock(page),
    ]),
   ),
  ));
 }
}
