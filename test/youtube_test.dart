import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/full_player_screen.dart';
import 'package:orchid/screens/search_screen.dart';
import 'package:orchid/screens/youtube_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/services/youtube_link.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:orchid/widgets/playback_source.dart';
import 'package:orchid/widgets/video_cover.dart';
import 'package:orchid/widgets/youtube_results.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

const _video = 'dQw4w9WgXcQ';

TrackResult _song({String? videoId, String? shareUrl}) => TrackResult(
    id: '1', title: 'Song', artist: 'Artist & Co', sourceId: 'x',
    sourceName: 'Catalog', videoId: videoId, shareUrl: shareUrl);

class _Player extends OrchidAudioPlayer {
  bool running = false;
  @override
  bool get playing => running;
  @override
  Future<void> openTrack(String url, String key) async {}
  @override
  Future<void> play() async => running = true;
  @override
  Future<void> pause() async => running = false;
  @override
  Future<void> setVolume(double v) async {}
  final progress = StreamController<Duration>.broadcast(sync: true);
  Duration at = Duration.zero;
  @override
  Duration get position => at;
  @override
  Stream<Duration> get progressStream => progress.stream;
  void moveTo(Duration to) => progress.add(at = to);
}

class _Source extends AddonService {
  _Source(this.stream);
  final StreamInfo stream;
  @override
  Future<StreamInfo> resolvePlayback(
          TrackResult track, List<InstalledAddon> addons) async => stream;
}

class _Web extends WebViewPlatform {
  final loaded = <String>[];
  final scripts = <String>[];
  late void Function(JavaScriptMessage) say;
  UrlChangeCallback? urlChanged;
  late NavigationRequestCallback navigate;
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _Controller(params, this);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _Delegate(params, this);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) => _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.web) : super.implementation();
  final _Web web;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async =>
      web.say = params.onMessageReceived;
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async =>
      web.loaded.add('page:$baseUrl');
  @override
  Future<void> runJavaScript(String javaScript) async =>
      web.scripts.add(javaScript);
  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      web.loaded.add('${params.uri}');
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params, this.web) : super.implementation();
  final _Web web;
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback cb) async =>
      web.navigate = cb;
  @override
  Future<void> setOnUrlChange(UrlChangeCallback cb) async =>
      web.urlChanged = cb;
  @override
  Future<void> setOnPageFinished(PageEventCallback cb) async => cb('');
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback cb) async {}
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _YouTubeAccount extends OrchidAccount {
  final asked = <(String, bool)>[];
  Exception? failure;
  @override
  bool get signedIn => true;
  @override
  Future<Map<String, dynamic>> searchAppleCatalog(String query) async => {};
  @override
  Future<Map<String, dynamic>> searchYouTube(String query,
      {required bool music}) async {
    asked.add((query, music));
    if (failure != null) throw failure!;
    return {'videos': [
      {'id': _video, 'title': 'Moon', 'channel': 'Rose - Topic', 'duration': 184},
      {'id': 'short', 'title': 'bad id', 'channel': 'x'},
    ]};
  }
}

void main() {
  Future<PlayerService> play(StreamInfo stream) async {
    SharedPreferences.setMockInitialValues({});
    final service = PlayerService(
        addonService: _Source(stream),
        player: _Player(),
        lyricsService: LyricsService(
            client: MockClient((_) async => http.Response('{}', 404))))
      ..keepPlaying = false;
    await service.playTrack(_song());
    return service;
  }

  test('a known video opens directly, anything else is searched for', () {
    String url(TrackResult track, {String? videoId}) =>
        '${YouTubeLink.forTrack(track, videoId: videoId)}';
    const watch = 'https://m.youtube.com/watch?v=$_video';
    expect(url(_song(), videoId: _video), watch);
    expect(url(_song(videoId: _video)), watch);
    expect(url(_song(shareUrl: 'https://youtu.be/$_video?t=3')), watch);
    expect(url(_song(
        shareUrl: 'https://music.youtube.com/watch?v=$_video&list=a')), watch);
    for (final track in [
      _song(), _song(videoId: 'nope'),
      _song(shareUrl: 'https://example.com/watch?v=$_video'),
    ]) {
      final uri = YouTubeLink.forTrack(track);
      expect(uri.path, '/results');
      expect(uri.queryParameters, {'search_query': 'Artist & Co Song'});
    }
  });

  test('only YouTube and Google sign-in pages stay in the viewer', () {
    for (final ok in [
      'https://m.youtube.com/watch?v=$_video', 'https://youtu.be/$_video',
      'https://consent.google.co.uk/x', 'https://accounts.google.com/x',
    ]) {
      expect(YouTubeLink.staysInApp(Uri.parse(ok)), isTrue, reason: ok);
    }
    for (final bad in [
      'https://notyoutube.com/', 'https://youtube.com.evil.test/',
      'http://m.youtube.com/', 'youtube://watch?v=$_video',
    ]) {
      expect(YouTubeLink.staysInApp(Uri.parse(bad)), isFalse, reason: bad);
    }
  });

  test('a matched add-on song brings its video along', () async {
    const addon = InstalledAddon(baseUrl: 'https://addon.test',
        manifest: AddonManifest(id: 'a', name: 'Aero', version: '1',
            resources: ['search', 'stream']));
    final service = AddonService(client: MockClient((request) async =>
        http.Response(jsonEncode(request.url.path == '/search'
            ? {'tracks': [{'id': 7, 'title': 'Song', 'artist': 'Artist & Co',
                'videoId': _video}]}
            : {'url': 'https://cdn.test/a.m4a'}), 200)));
    final stream = await service.resolvePlayback(_song(), [addon]);
    expect(stream.videoId, _video);
  });

  testWidgets('the player says where a song comes from', (tester) async {
    for (final (stream, icon, quality) in [
      (const StreamInfo(url: 'https://r1.googlevideo.com/x', via: 'Aero',
          codec: 'aac'), BootstrapIcons.youtube, 'AAC (reported)'),
      (const StreamInfo(url: 'https://a.test/x', via: 'Aero',
          service: 'Spotify'), BootstrapIcons.spotify, null),
      (const StreamInfo(url: 'https://a.test/x', quality: 'preview',
          via: 'iTunes preview'), BootstrapIcons.apple, 'Preview'),
    ]) {
      final service = (await tester.runAsync(() => play(stream)))!;
      await tester.pumpWidget(
          ShadcnApp(home: Scaffold(child: PlaybackSource(service))));
      expect(find.byIcon(icon), findsOneWidget);
      if (quality != null) expect(find.text(quality), findsOneWidget);
      service.dispose();
    }
  });

  testWidgets('watching pauses the song and closing carries on',
      (tester) async {
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
      opened.add((call.arguments as Map)['url']);
      return true;
    });
    final web = _Web();
    WebViewPlatform.instance = web;
    final service = (await tester.runAsync(() => play(
        const StreamInfo(url: 'https://a.test/x', videoId: _video))))!;
    addTearDown(service.dispose);
    final audio = service.player as _Player;
    expect(audio.running, isTrue);
    late BuildContext context;
    await tester.pumpWidget(ShadcnApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    unawaited(openYouTube(context, service, service.current!));
    await tester.pumpAndSettle();
    expect(find.byType(YouTubeScreen), findsOneWidget);
    expect(audio.running, isFalse);
    expect(web.loaded, ['https://m.youtube.com/watch?v=$_video']);

    Future<NavigationDecision> go(String url, {bool main = true}) async =>
        await web.navigate(NavigationRequest(url: url, isMainFrame: main));
    expect(await go('https://m.youtube.com/results'),
        NavigationDecision.navigate);
    expect(await go('https://ads.test/', main: false),
        NavigationDecision.navigate);
    expect(await go('youtube://watch'), NavigationDecision.prevent);
    expect(opened, isEmpty);
    expect(await go('https://example.com/'), NavigationDecision.prevent);
    await tester.pump();
    expect(opened, ['https://example.com/']);

    await tester.tap(find.byType(OrchidBackButton));
    await tester.pumpAndSettle();
    expect(find.byType(YouTubeScreen), findsNothing);
    expect(web.loaded.last, 'about:blank');
    expect(audio.running, isTrue);
  });

  testWidgets('the video follows the song silently in place of the cover',
      (tester) async {
    final web = _Web();
    WebViewPlatform.instance = web;
    final audio = _Player()..running = true;
    addTearDown(audio.dispose);
    var failed = 0;
    await tester.pumpWidget(ShadcnApp(home: SizedBox.square(dimension: 300,
        child: VideoCover(videoId: _video, player: audio,
            fallback: const Text('cover'), onFailure: () => failed++))));
    double cover() => tester.widget<AnimatedOpacity>(find.ancestor(
        of: find.text('cover'), matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(web.loaded, ['page:https://dev.blossomvale.orchid']);
    expect(cover(), 1);
    audio.at = const Duration(seconds: 30);
    web.say(const JavaScriptMessage(message: 'ready'));
    expect(web.scripts, ['follow(30.0,true)']);
    web.say(const JavaScriptMessage(message: 'playing'));
    await tester.pumpAndSettle();
    expect(cover(), 0);
    // Ordinary progress says nothing; a seek and a pause do.
    audio.moveTo(const Duration(milliseconds: 30500));
    expect(web.scripts, hasLength(1));
    audio.moveTo(const Duration(seconds: 90));
    audio.running = false;
    audio.moveTo(const Duration(seconds: 90));
    expect(web.scripts.skip(1), ['follow(90.0,true)', 'follow(90.0,false)']);
    web.say(const JavaScriptMessage(message: 'error'));
    await tester.pumpAndSettle();
    expect(cover(), 1);
    expect(failed, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chosen video covers the open player and its menu turns it off',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    final web = _Web();
    WebViewPlatform.instance = web;
    final service = (await tester.runAsync(
        () => play(const StreamInfo(url: 'https://a.test/x'))))!;
    addTearDown(service.dispose);
    final library = MusicLibrary();
    addTearDown(library.dispose);
    await tester.pumpWidget(ShadcnApp(
        home: FullPlayerScreen(player: service, library: library)));
    await tester.pump();
    expect(find.byIcon(LucideIcons.youtube), findsNothing);
    expect(find.byType(VideoCover), findsNothing);

    Future<void> menu(String item) async {
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis).hitTestable());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text(item), 80,
          scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    Future<void> choose() async {
      await menu('Watch on YouTube');
      web.urlChanged!(const UrlChange(
          url: 'https://m.youtube.com/watch?v=$_video'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use as cover'));
      await tester.pumpAndSettle();
      expect(find.byType(YouTubeScreen), findsNothing);
      expect(
          tester.widget<VideoCover>(find.byType(VideoCover)).videoId, _video);
    }

    await choose();
    await menu('Turn off video covers');
    expect(find.byType(VideoCover), findsNothing);
    await choose();

    // A blocked video gives the cover back.
    web.say(const JavaScriptMessage(message: 'error'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(VideoCover), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  test('only an exact add-on match supplies a video', () async {
    const addon = InstalledAddon(baseUrl: 'https://addon.test',
        manifest: AddonManifest(id: 'a', name: 'Aero', version: '1',
            resources: ['search']));
    Future<String?> find(String title) => AddonService(client: MockClient(
        (_) async => http.Response(jsonEncode({'tracks': [
          {'id': 7, 'title': title, 'artist': 'Artist & Co', 'videoId': _video}
        ]}), 200))).findVideo(_song(), [addon]);
    expect(await find('Song'), _video);
    expect(await find('Another'), isNull);
  });

  test('an add-on song is named after the service behind it', () {
    String label(Map<String, dynamic> json) => TrackResult.fromAddonJson(
        {'id': 'abc', 'title': 'Song', 'artist': 'Artist', ...json},
        addonBaseUrl: 'https://addon.test', addonName: 'Aero',
        canStream: true).sourceLabel;
    expect(label({}), 'Aero');
    expect(label({'source': 'Aero'}), 'Aero');
    expect(label({'provider': 'youtube_music'}), 'YouTube');
    expect(label({'source': 'spotify', 'videoId': _video}), 'Spotify');
    expect(label({'videoId': _video, 'spotifyTrackId': 'x'}), 'YouTube');
    expect(label({'spotifyTrackId': 'x'}), 'Spotify');
    expect(label({'id': 'spotify:track:1'}), 'Spotify');
    expect(label({'id': 'yt:$_video'}), 'YouTube');
    expect(label({'url': 'https://open.spotify.com/track/1'}), 'Spotify');
    expect(label({'externalUrl': 'https://youtu.be/$_video'}), 'YouTube');
    expect(label({'url': 'https://spotify.evil.test/1'}), 'Aero');
    expect(label({'id': 12, 'url': 'not a url'}), 'Aero');
  });

  for (final width in [390.0, 1100.0]) {
    testWidgets('search results show their source at width $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      final library = MusicLibrary()..favorites.add(SavedSong(
          'Moon', 'An artist with a very long name indeed ' * 3));
      final service = PlayerService(addonService: AddonService());
      addTearDown(service.dispose);
      await tester.pumpWidget(ShadcnApp(home: SearchScreen(
          header: const SizedBox.shrink(), account: OrchidAccount(),
          player: service, library: library, addons: const [],
          addonService: service.addonService)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Your Library'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'Moon');
      await tester.pumpAndSettle();
      expect(tester.widget<SourceIcon>(find.byType(SourceIcon)).name,
          'Library');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('YouTube search waits for Search, then opens what is tapped',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    final web = _Web();
    WebViewPlatform.instance = web;
    final account = _YouTubeAccount();
    final service = PlayerService(addonService: AddonService());
    addTearDown(service.dispose);
    await tester.pumpWidget(ShadcnApp(home: SearchScreen(
        header: const SizedBox.shrink(), account: account,
        player: service, library: MusicLibrary(), addons: const [],
        addonService: service.addonService)));
    await tester.pumpAndSettle();
    // The filters appear once there is something to look for.
    await tester.enterText(find.byType(EditableText), 'mo');
    await tester.pump();
    // Test glyphs are wide, so the row has to scroll.
    await tester.drag(find.text('Artists'), const Offset(-200, 0));
    await tester.pump();
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(account.asked, [('mo', true)]);
    account.asked.clear();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'moon');
    await tester.pump(const Duration(seconds: 2));
    expect(account.asked, isEmpty);
    expect(find.text('Press Search to look on YouTube'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(account.asked, [('moon', true)]);
    expect(find.text('Rose'), findsOneWidget);
    expect(find.text('3:04'), findsOneWidget);
    expect(find.text('bad id'), findsNothing);

    account.failure = const OrchidAuthException(429, 'Limit reached');
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();
    expect(account.asked.last, ('moon', false));
    expect(find.text('Limit reached'), findsOneWidget);
    account.failure = Exception('Invalid API response (HTTP 404).');
    await tester.tap(find.text('Songs').last);
    await tester.pumpAndSettle();
    expect(find.text('YouTube search is not set up on this server'),
        findsOneWidget);
    account.failure = null;
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(YouTubeVideoTile));
    await tester.pumpAndSettle();
    expect(web.loaded, ['https://m.youtube.com/watch?v=$_video']);
    await tester.tap(find.byType(OrchidBackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your Library'));
    await tester.pumpAndSettle();
    expect(find.text('YouTube'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
