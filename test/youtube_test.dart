import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/youtube_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/services/youtube_link.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:orchid/widgets/playback_source.dart';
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
  Future<void> setOnPageFinished(PageEventCallback cb) async => cb('');
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback cb) async {}
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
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
    for (final (stream, text) in [
      (const StreamInfo(url: 'https://a.test/x', via: 'Aero', codec: 'aac'),
          'Aero · AAC (reported)'),
      (const StreamInfo(url: 'https://r1.googlevideo.com/x', via: 'Aero'),
          'YouTube · Aero'),
      (const StreamInfo(url: 'https://a.test/x', quality: 'preview',
          via: 'iTunes preview'), 'iTunes preview'),
    ]) {
      final service = (await tester.runAsync(() => play(stream)))!;
      await tester.pumpWidget(
          ShadcnApp(home: Scaffold(child: PlaybackSource(service))));
      expect(find.text(text), findsOneWidget);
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
}
