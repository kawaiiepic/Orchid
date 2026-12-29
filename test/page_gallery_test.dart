import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/app.dart';
import 'package:orchid/screens/library_screen.dart';
import 'package:orchid/screens/search_screen.dart';
import 'package:orchid/screens/shell_screen.dart';
import 'package:orchid/services/orchid_connect.dart';
import 'package:orchid/widgets/desktop_sidebar.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Walks the real app, page by page, against a small in-memory server and
/// checks that nothing overflows or throws. To also save screenshots:
///
///   flutter test test/page_gallery_test.dart \
///     --dart-define=ORCHID_GALLERY=/path/to/folder
const _out = String.fromEnvironment('ORCHID_GALLERY');

const _names = [
  ('Paper Lanterns', 'Juniper Vale', 'Slow Weather'),
  ('Northbound', 'Juniper Vale', 'Slow Weather'),
  ('Glass Harbor', 'The Tidewater Club', 'Harbor Lights'),
  ('Every Other Sunday', 'Mara Ellison', 'Every Other Sunday - Single'),
  ('Velvet Static', 'Night Arcade', 'Arcade Hours'),
  ('Orange Season', 'Coastline Radio', 'Orange Season'),
  ('Half the Moon', 'Mara Ellison', 'Letters Home'),
  ('Kites', 'Coastline Radio', 'Orange Season'),
  ('Something Like Home', 'Wren & Fable', 'Small Hours'),
  ('Overgrown', 'Wren & Fable', 'Small Hours'),
  ('Afterimage', 'Night Arcade', 'Arcade Hours'),
  ('Blue Hour', 'The Tidewater Club', 'Harbor Lights'),
];

String _art(String key) =>
    'https://art.example/${Uri.encodeComponent(key)}/600x600bb.jpg';

Map<String, dynamic> _song(int i) {
  final (title, artist, album) = _names[i % _names.length];
  return {
    'id': '${1000 + i}', 'title': title, 'name': title, 'artist': artist,
    'album': album, 'image': _art(album), 'artwork': _art(album),
    'duration': 171 + i * 13 % 90, 'plays': 214 - i * 13,
  };
}

final _songs = [for (var i = 0; i < _names.length; i++) _song(i)];

Map<String, dynamic> _playlist(String id, String name, List<int> songs,
        {bool pinned = false, String? folder}) =>
    {
      'id': id, 'name': name, 'pinned': pinned, 'folderId': folder,
      'creator': 'Sam', 'createdAt': '2026-05-02T10:00:00Z',
      'updatedAt': '2026-11-20T10:00:00Z',
      'songs': [for (final i in songs) _songs[i]],
    };

List<Map<String, dynamic>> _releases(String? artist) {
  final seen = <String>{};
  return [
    for (final (i, (_, by, album)) in _names.indexed)
      if ((artist == null || by == artist) && seen.add(album))
        {
          'wrapperType': 'collection', 'collectionType': 'Album',
          'collectionId': 500 + _names.indexWhere((n) => n.$3 == album),
          'collectionName': album, 'artistName': by, 'artistId': 7,
          'artworkUrl100': _art(album).replaceAll('600x600', '100x100'),
          'trackCount': album.endsWith('Single') ? 1 : 10 + i,
          'releaseDate': '2026-03-0${i % 9 + 1}T12:00:00Z',
          'primaryGenreName': 'Alternative',
        },
  ];
}

List<Map<String, dynamic>> _itunesSongs(bool Function((String, String, String)) test) => [
      for (final (i, n) in _names.indexed)
        if (test(n))
          {
            'wrapperType': 'track', 'kind': 'song', 'trackId': 1000 + i,
            'trackName': n.$1, 'artistName': n.$2, 'collectionName': n.$3,
            'trackTimeMillis': (171 + i * 13 % 90) * 1000, 'trackNumber': i + 1,
            'artworkUrl100': _art(n.$3).replaceAll('600x600', '100x100'),
            'previewUrl': 'https://audio.example/$i.m4a',
            'primaryGenreName': 'Alternative',
            'releaseDate': '2026-03-01T12:00:00Z',
          },
    ];

Object? _reply(Uri uri) {
  final query = uri.queryParameters;
  if (uri.host == 'itunes.apple.com') {
    final id = int.tryParse(query['id'] ?? '');
    if (uri.path == '/lookup') {
      if (id == 7 || id == null) {
        return {'results': query['entity'] == 'album'
            ? _releases('Juniper Vale') + _releases('Wren & Fable')
            : _itunesSongs((n) => true)};
      }
      final album = _names[(id - 500).clamp(0, _names.length - 1)].$3;
      return {'results': _itunesSongs((n) => n.$3 == album)};
    }
    return {'results': switch (query['entity']) {
      'album' => _releases(null),
      'musicArtist' => [for (final a in {for (final n in _names) n.$2})
        {'artistName': a, 'artistId': 7}],
      _ => _itunesSongs((_) => true),
    }};
  }
  if (uri.host == 'addon.example') {
    if (uri.path == '/search') return {'tracks': _songs};
    if (uri.path.startsWith('/stream/')) return {'url': 'https://addon.example/audio.wav'};
  }
  if (uri.host == 'accounts.spotify.com') return {'access_token': 'token'};
  if (uri.host == 'api.spotify.com') {
    return uri.path.endsWith('/items')
        ? {'items': [for (final song in _songs.take(3)) {'item': {
            'name': song['title'], 'type': 'track', 'duration_ms': 180000,
            'artists': [{'name': song['artist']}], 'album': {'name': song['album'], 'images': []}}}]}
        : {'name': 'Borrowed Mix', 'owner': {'display_name': 'Robin'}};
  }
  if (uri.host == 'api.deezer.com') {
    return {'data': [{'name': query['q'],
      'picture_xl': 'https://cdn.dzcdn.net/artist/${Uri.encodeComponent(query['q'] ?? '')}'}]};
  }
  if (uri.host == 'lrclib.net') {
    const words = ['We hung the paper lanterns low', 'And watched the harbor turn to gold',
      'You said the winter would be slow', 'I said I never mind the cold',
      'So leave a light on by the door', 'And I will find my own way home',
      'We never needed any more', 'Than one good song to call our own'];
    final row = {'trackName': 'Paper Lanterns', 'artistName': 'Juniper Vale',
      'albumName': 'Slow Weather', 'duration': 171, 'plainLyrics': words.join('\n'),
      'syncedLyrics': [for (final (i, w) in words.indexed) '[00:0$i.00] $w'].join('\n')};
    return uri.path == '/api/get' ? row : [row];
  }
  if (uri.host == 'api.github.com') {
    return uri.path.endsWith('contributors')
        ? [{'login': 'kawaiiepic', 'contributions': 120}] : [{'sha': 'abc1234'}];
  }
  return switch (uri.path) {
    '/users/verify' => {'user': {'username': 'Sam Rivers', 'email': 'sam@example.org'}},
    '/lastfm' => {'connected': false},
    '/library' => {
      'revision': 1,
      'library': {
        'favorites': [_songs[0], _songs[3], _songs[4], _songs[8]],
        'playlistFolders': [{'id': 'f1', 'name': 'Road Trips'}],
        'savedArtists': {'Juniper Vale': null, 'Night Arcade': null},
        'savedPlaylistIds': ['p1'],
        'playlists': [
          _playlist('__orchid_saved_library__', 'Library', [for (var i = 0; i < 12; i++) i]),
          _playlist('p1', 'Evening Drive', [0, 2, 4, 6, 8, 10], pinned: true),
          _playlist('p2', 'Work Focus', [3, 5, 8, 9], pinned: true),
          _playlist('p3', 'Coast Highway', [5, 7, 11], folder: 'f1'),
          _playlist('p4', 'Sunday Kitchen', [1, 6, 9, 3]),
        ],
      },
    },
    '/addons' => {'revision': 1, 'addons': [
      {'baseUrl': 'https://addon.example', 'manifest': {'id': 'a', 'name': 'Home Server',
        'version': '1.2.0', 'description': 'Songs from your own server.',
        'resources': ['search', 'stream'], 'types': ['track']}},
    ]},
    '/home' => {
      'recent': _songs, 'charts': _songs.reversed.toList(),
      'featuredAlbums': [for (final i in [2, 4, 0, 5, 8]) {..._songs[i], 'name': _songs[i]['album']}],
      'topTracks': _songs, 'topAlbums': [for (final i in [0, 2, 4, 5, 8]) {..._songs[i], 'name': _songs[i]['album'], 'title': _songs[i]['album']}],
      'topArtists': [for (final i in [0, 2, 3, 4, 8]) {'name': _songs[i]['artist'], 'plays': 90 - i}],
    },
    '/daily-mixes' => {'mixes': [for (var m = 0; m < 4; m++) {'tracks': [for (var i = 0; i < 8; i++) _songs[(i + m * 3) % 12]]}]},
    '/top-songs' => {'songs': _songs},
    '/history' => {'songs': _songs},
    '/radio' => {'songs': _songs, 'nextOffset': 20},
    '/replay' => {
      'periods': ['2026-11', '2026-12'],
      'stats': {'plays': 1284, 'songs': 312, 'artists': 96, 'seconds': 262800, 'timedPlays': 1200},
      'previous': {'seconds': 220000},
      'topSongs': _songs.take(6).toList(),
      'topArtists': [for (final i in [0, 2, 3, 4, 8]) {'name': _songs[i]['artist'], 'plays': 90 - i}],
      'topAlbums': [for (final i in [0, 2, 4, 5, 8]) {..._songs[i], 'name': _songs[i]['album']}],
      'topGenres': [{'name': 'Alternative', 'plays': 420}, {'name': 'Indie Pop', 'plays': 310}, {'name': 'Electronic', 'plays': 98}],
    },
    '/collaborations' => {'playlists': [
      {..._playlist('c1', 'Lake House', [0, 5, 9, 11]), 'revision': 2, 'owner': true, 'members': 3},
    ]},
    '/apple/artist' => {
      'genres': ['Alternative', 'Indie Pop'], 'monthlyListeners': 1284000,
      'biography': 'Juniper Vale writes quiet, wide-screen songs about weather, distance and the people who wait up. '
          'Recorded in a converted boathouse, Slow Weather is their third album.',
      'similarArtists': ['Wren & Fable', 'Mara Ellison', 'Coastline Radio'],
      'musicVideos': [{'title': 'Paper Lanterns', 'image': _art('video')}, {'title': 'Northbound', 'image': _art('video2')}],
      'albums': [], 'tracks': _songs.take(2).toList(),
    },
    '/apple/search' => {
      'tracks': _songs, 'albums': [for (final i in [0, 2, 4]) {..._songs[i], 'title': _songs[i]['album'], 'id': '${500 + i}'}],
      'artists': [{'name': 'Juniper Vale'}, {'name': 'Wren & Fable'}],
      'playlists': [{'id': 'pl1', 'name': 'Alternative Essentials', 'curator': 'Alternative', 'image': _art('ess')}],
    },
    '/youtube/search' => {'videos': [
      {'id': 'aaaaaaaaaaa', 'title': 'Paper Lanterns (Official Audio)', 'channel': 'Juniper Vale - Topic', 'image': _art('yt1'), 'duration': 171},
      {'id': 'bbbbbbbbbbb', 'title': 'Northbound (Live at the Boathouse)', 'channel': 'Juniper Vale', 'image': _art('yt2'), 'duration': 243},
    ]},
    '/connect' || '/connect/devices' => {'devices': [], 'commands': []},
    _ when uri.path.startsWith('/apple/playlists/') => {'tracks': _songs},
    _ => null,
  };
}

/// Any image URL gets a cover drawn from its text, so pages look populated.
class _Images extends HttpOverrides {
  final Map<String, Uint8List> covers;
  _Images(this.covers);
  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client(covers);
}

class _Client implements HttpClient {
  final Map<String, Uint8List> covers;
  _Client(this.covers);
  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _Request(covers.values.elementAt(url.path.hashCode % covers.length));
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Request implements HttpClientRequest {
  final Uint8List bytes;
  _Request(this.bytes);
  @override
  final HttpHeaders headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => _Response(bytes);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Headers implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  final Uint8List bytes;
  _Response(this.bytes);
  @override
  int get statusCode => 200;
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(bytes).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Future<Map<String, Uint8List>> _drawCovers() async {
  const palettes = [
    [0xFF0B2A5B, 0xFF7FB2E5, 0xFFF3D9B1], [0xFFB3261E, 0xFFF7A072, 0xFFFFE8D6],
    [0xFF1E3D34, 0xFF74A57F, 0xFFE9F5DB], [0xFF3B1C52, 0xFFD16BA5, 0xFFFFC8DD],
    [0xFFE08E1B, 0xFFFFD166, 0xFF4A2C0A], [0xFF20232A, 0xFF8D99AE, 0xFFEF233C],
    [0xFF0A6E7C, 0xFF9AD9DB, 0xFFF8F4E3], [0xFFD8CBB8, 0xFF7A5C45, 0xFF2B211B],
  ];
  final covers = <String, Uint8List>{};
  for (final (i, colors) in palettes.indexed) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const box = Rect.fromLTWH(0, 0, 400, 400);
    canvas.drawRect(box, Paint()..shader = ui.Gradient.linear(Offset.zero,
        const Offset(300, 400), [Color(colors[0]), Color(colors[1])]));
    canvas.drawCircle(Offset(110 + i * 26, 140 + i * 9), 88, Paint()..color = Color(colors[2]));
    canvas.drawPath(Path()..moveTo(0, 300)..quadraticBezierTo(150, 190 + i * 10, 400, 320)
      ..lineTo(400, 400)..lineTo(0, 400)..close(), Paint()..color = Color(colors[0]).withValues(alpha: .8));
    final image = await recorder.endRecording().toImage(400, 400);
    covers['$i'] = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }
  return covers;
}

Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest) {
    final loader = FontLoader(entry['family']);
    for (final font in entry['fonts']) {
      loader.addFont(rootBundle.load(font['asset']));
    }
    await loader.load();
  }
  // Test runs have no system fonts. Borrow San Francisco if it is installed.
  final sf = File('/usr/share/fonts/SF Pro/SF-Pro.ttf');
  if (_out.isNotEmpty && sf.existsSync()) {
    for (final family in ['SF Pro', '.SF Pro Text', '.SF Pro Display', 'CupertinoSystemText', 'CupertinoSystemDisplay']) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(sf.readAsBytesSync())))).load();
    }
  }
}

void main() {
  late Map<String, Uint8List> covers;
  late Directory storage;
  tearDownAll(() => storage.delete(recursive: true));
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    storage = await Directory.systemTemp.createTemp('orchid-gallery');
    // The AirPlay button is a native view.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, (call) async => null);
    await _loadFonts();
    covers = await _drawCovers();
    for (final channel in ['plugins.flutter.io/path_provider', 'com.tekartik.sqflite']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(channel), (call) async => storage.path);
    }
  });

  for (final (name, platform, size, brightness) in [
    ('mac-light', TargetPlatform.linux, const Size(1280, 860), Brightness.light),
    ('mac-dark', TargetPlatform.linux, const Size(1280, 860), Brightness.dark),
    ('ios-light', TargetPlatform.iOS, const Size(402, 874), Brightness.light),
    ('ios-dark', TargetPlatform.iOS, const Size(402, 874), Brightness.dark),
    ('mac-features', TargetPlatform.linux, const Size(1280, 860), Brightness.light),
    ('ios-features', TargetPlatform.iOS, const Size(402, 874), Brightness.light),
  ]) {
    testWidgets('every page renders: $name', (t) async {
      final phone = platform == TargetPlatform.iOS;
      debugDefaultTargetPlatformOverride = platform;
      SharedPreferences.setMockInitialValues({
        'orchid_petal_token': 'token',
        'orchid_recent_searches_v1': ['Juniper Vale', 'Harbor Lights'],
        'orchid_last_track': jsonEncode({'id': '1000', 'title': 'Paper Lanterns',
          'artist': 'Juniper Vale', 'album': 'Slow Weather', 'artwork': _art('Slow Weather'),
          'duration': 171, 'sourceId': 'itunes', 'sourceName': 'iTunes'}),
      });
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = size * 2;
      if (phone) {
        t.view.padding = const FakeViewPadding(top: 124, bottom: 68);
        t.view.viewPadding = const FakeViewPadding(top: 124, bottom: 68);
      }
      t.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      final previous = HttpOverrides.current;
      HttpOverrides.global = _Images(covers);
      addTearDown(() => HttpOverrides.global = previous);

      final boundary = GlobalKey();
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await t.pump(const Duration(milliseconds: 160));
        }
      }

      final problems = <String>[];
      Future<void> shot(String label) async {
        await settle();
        final error = t.takeException();
        if (error != null) problems.add('$label: ${'$error'.split('\n').first}');
        if (_out.isEmpty) return;
        await t.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: phone ? 2 : 1);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$_out/$name-$label.png').writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<bool> tap(Finder finder, {bool last = false}) async {
        final target = finder.hitTestable();
        if (target.evaluate().isEmpty) {
          problems.add('missing: $finder');
          return false;
        }
        await t.tap(last ? target.last : target.first);
        await settle();
        return true;
      }

      Future<void> scrollBy(double dy) async {
        await t.dragFrom(Offset(size.width * .62, size.height * .55), Offset(0, -dy));
        await settle();
      }

      var online = true;
      await http.runWithClient(() async {
        await t.pumpWidget(RepaintBoundary(key: boundary, child: const OrchidApp(home: ShellScreen())));
        await settle();
        await settle();
        if (name.endsWith('features')) {
          await _features(t, phone, shot, tap, scrollBy, problems, settle);
        } else {
          await _walk(t, phone, shot, tap, scrollBy);
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
        // Before signing in, and with a saved sign-in but no connection.
        for (final (label, saved) in [('70-sign-in', false), ('71-offline', true)]) {
          final prefs = await SharedPreferences.getInstance();
          online = false;
          saved ? await prefs.setString('orchid_petal_token', 'other') : await prefs.remove('orchid_petal_token');
          await t.pumpWidget(RepaintBoundary(key: boundary, child: OrchidApp(key: ValueKey(label), home: const ShellScreen())));
          await settle();
          expect(find.textContaining(saved ? 'connect to Orchid' : 'Orchid'), findsWidgets);
          await shot(label);
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 5));
        }
      }, () => MockClient((request) async {
            if (!online) throw http.ClientException('Offline');
            if (request.url.path == '/audio.wav') {
              return http.Response.bytes([...'RIFF0000WAVE'.codeUnits, ...List.filled(64, 0)], 200);
            }
            if (request.url.host == 'art.example') {
              return http.Response.bytes(covers.values.first, 200);
            }
            if (request.url.path == '/lastfm' && name.endsWith('features')) {
              return http.Response(jsonEncode({'connected': true, 'username': 'samrivers'}), 200);
            }
            final body = _reply(request.url);
            return body == null
                ? http.Response('{}', 404)
                : http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
          }));
      debugDefaultTargetPlatformOverride = null;
      OrchidConnect.active = null;
      expect(problems, isEmpty);
    });
  }
}

Future<void> _walk(
  WidgetTester t,
  bool phone,
  Future<void> Function(String) shot,
  Future<bool> Function(Finder, {bool last}) tap,
  Future<void> Function(double) scrollBy,
) async {
  final back = find.bySemanticsLabel('Back');
  await shot('01-home');
  await scrollBy(620);
  await shot('02-home-lower');
  Future<bool> tab(String label) async {
    // Scrolling folds the dock down to the current tab.
    final folded = find.bySemanticsLabel('Show navigation').hitTestable();
    if (phone && folded.evaluate().isNotEmpty) await tap(folded);
    return tap(find.text(label), last: phone);
  }
  await tab('New');
  await shot('03-new');
  await tab('Radio');
  await shot('04-radio');
  await tab('Search');
  await shot('05-search');
  // Search results, then an album, artist and song.
  Future<void> type(String text) async {
    final field = find.byType(EditableText).hitTestable().first;
    await t.showKeyboard(field);
    await t.enterText(field, text);
    await t.pump(const Duration(milliseconds: 600));
    await t.testTextInput.receiveAction(TextInputAction.search);
  }

  Future<void> scrollHome() async {
    for (var i = 0; i < 4; i++) {
      await scrollBy(-1400);
    }
  }

  await tap(find.byType(EditableText));
  await shot('05a-search-focused');
  await type('paper');
  await shot('05b-search-results');
  await scrollBy(500);
  await shot('05c-search-results-lower');
  await scrollHome();
  // Bring every filter into view on narrow screens.
  Future<void> filters() async {
    if (phone) await t.drag(find.text('Top Results').hitTestable(), const Offset(-230, 0));
    await t.pump(const Duration(seconds: 1));
  }
  await filters();
  for (final kind in ['Songs', 'Albums']) {
    if (await tap(find.text(kind), last: false)) {
      await shot('05d-search-${kind.toLowerCase()}');
    }
  }
  FocusManager.instance.primaryFocus?.unfocus();
  if (await tap(find.text('Harbor Lights'))) {
    await shot('20-album');
    await scrollBy(420);
    await shot('21-album-lower');
    await scrollHome();
    if (await tap(find.text('The Tidewater Club'))) {
      await shot('22-artist');
      await scrollBy(560);
      await shot('23-artist-lower');
      await tap(back, last: true);
    }
    await tap(back, last: true);
  }
  // Song menu and song page.
  if (await tap(find.text('Songs')) ) {
    FocusManager.instance.primaryFocus?.unfocus();
    // Queue a few songs so the queue has something to show.
    for (final title in ['Glass Harbor', 'Velvet Static', 'Orange Season']) {
      final row = find.text(title).hitTestable();
      if (phone) {
        await t.longPress(row.first);
      } else {
        await t.tap(row.first, buttons: kSecondaryButton);
      }
      await t.pump(const Duration(milliseconds: 500));
      await tap(find.text(phone ? 'Queue' : 'Add to Queue'), last: true);
    }
    final row = find.text('Northbound').hitTestable();
    if (row.evaluate().isNotEmpty) {
      if (phone) {
        await t.longPress(row.first);
      } else {
        await t.tap(row.first, buttons: kSecondaryButton);
      }
      await shot('24-song-menu');
      if (await tap(find.text(phone ? 'View Song & Lyrics' : 'View Song'))) {
        await shot('25-song');
        await scrollBy(500);
        await shot('26-song-lower');
        await tap(back, last: true);
      }
    }
  }
  if (phone) {
    await tab('Library');
    await shot('06-library');
    for (final (i, section) in ['Playlists', 'Artists', 'Albums', 'Songs', 'Downloaded'].indexed) {
      if (await tap(find.text(section))) {
        await shot('0${7 + i}-library-${section.toLowerCase()}'.replaceFirst('010', '10').replaceFirst('011', '11'));
        await tap(back);
      }
    }
  } else {
    for (final (i, section) in ['Recently Added', 'Artists', 'Albums', 'Songs', 'Downloaded', 'Replay', 'All Playlists', 'Favorite Songs', 'Evening Drive'].indexed) {
      await tab(section);
      await shot('${10 + i}-${section.toLowerCase().replaceAll(' ', '-')}');
    }
  }

  // Now Playing.
  if (phone) {
    final open = find.bySemanticsLabel(RegExp('^Open Now Playing'));
    if (await tap(open)) {
      await shot('30-player');
      await tap(find.bySemanticsLabel('Lyrics'));
      await shot('31-player-lyrics');
      await tap(find.bySemanticsLabel('Queue'));
      await shot('32-player-queue');
      await tap(find.bySemanticsLabel('Lyrics'));
      if (await tap(find.bySemanticsLabel('Search lyrics'))) {
        await shot('34-lyrics-search');
        // Choosing a result fills the lyrics view.
        await tap(find.textContaining('Synced'), last: true);
        await shot('35-lyrics');
      }
      await tap(find.bySemanticsLabel('Audio Output'));
      await shot('33-audio-output');
      await tap(find.text('Done'));
      await tap(find.bySemanticsLabel('Minimize player'));
    }
    await tab('Home');
    await scrollHome();
    await tap(find.bySemanticsLabel(RegExp('^Account settings')));
  } else {
    await tab('Home');
    await tap(find.bySemanticsLabel('Lyrics'));
    await shot('27-side-lyrics');
    await tap(find.bySemanticsLabel('Queue'));
    await shot('28-side-queue');
    await tap(find.bySemanticsLabel('Queue'), last: true);
    if (await tap(find.bySemanticsLabel(RegExp('^Open Now Playing')))) {
      await shot('30-player');
      if (await tap(find.bySemanticsLabel('Search lyrics'))) {
        await shot('34-lyrics-search');
        // Choosing a result fills the lyrics view.
        await tap(find.textContaining('Synced'), last: true);
        await shot('35-lyrics');
      }
      await tap(find.bySemanticsLabel('Queue'), last: true);
      await shot('32-player-queue');
      await tap(find.bySemanticsLabel('Audio output'), last: true);
      await shot('33-audio-output');
      await tap(find.text('Done'));
      await tap(find.bySemanticsLabel('Minimize player'));
    }
    await tap(find.bySemanticsLabel(RegExp('^Account settings')));
  }
  await shot('40-settings');
  for (final (i, section) in ['Account', 'Lyrics', 'Sources', 'Connections', 'App Info'].indexed) {
    if (await tap(find.text(section), last: !phone && section == 'Account')) {
      await shot('${41 + i}-settings-${section.toLowerCase().replaceAll(' ', '-')}');
      if (phone) await tap(back, last: true);
    }
  }
  if (phone) await tap(back, last: true);
  // Feature pages opened from Home.
  Future<bool> reveal(Finder finder) async {
    for (var i = 0; i < 9 && finder.hitTestable().evaluate().isEmpty; i++) {
      await scrollBy(260);
    }
    // Clear of the floating player.
    await scrollBy(120);
    return finder.hitTestable().evaluate().isNotEmpty;
  }

  for (final (i, page) in ['Replay', 'Top Songs', 'Mix Builder'].indexed) {
    await tab('Home');
    await scrollHome();
    await reveal(find.text('Made for You'));
    await t.ensureVisible(find.text(page).last);
    await t.pump(const Duration(milliseconds: 400));
    if (await tap(find.text(page), last: true)) {
      await shot('${50 + i}-${page.toLowerCase().replaceAll(' ', '-')}');
      if (page == 'Mix Builder' && await tap(find.text('Jazz, soul'))) {
        await shot('53-mix-built');
      }
      if (phone) await tap(back, last: true);
    }
  }
  await tab('Home');
  await scrollHome();
  if (await tap(find.text('Recently Played'))) {
    await shot('54-recently-played');
    await tap(back, last: true);
  }
  // Playlists: page, menu, editor and shared playlists.
  if (phone) {
    await tab('Library');
    await tap(find.text('Playlists'));
    await tap(find.text('Shared playlists'));
  } else {
    await tab('All Playlists');
    await tap(find.bySemanticsLabel('Shared playlists'));
  }
  await shot('55-shared-playlists');
  if (await tap(find.text('Lake House'))) {
    await shot('56-shared-playlist');
    await tap(back, last: true);
  }
  await tap(back, last: true);
  await tap(find.text('Evening Drive'), last: !phone);
  await shot('57-playlist');
  await tap(find.bySemanticsLabel('More options'), last: phone);
  await shot('58-playlist-menu');
  if (await tap(find.text('Edit playlist'))) {
    await shot('59-playlist-editor');
    await tap(find.text('Add songs'));
    await shot('60-playlist-editor-add');
    await tap(find.text('Cancel'), last: true);
  }
  // Library and YouTube search.
  await tab('Search');
  await scrollHome();
  await tap(find.text('Your Library'));
  await shot('61-library-search');
  await tap(find.text('Catalog'));
  await filters();
  await tap(find.text('YouTube'));
  await shot('62-youtube-search');
}

/// Uses the features that the redesign moved into menus and toolbars, and
/// checks that each one still changes what is on screen.
Future<void> _features(
  WidgetTester t,
  bool phone,
  Future<void> Function(String) shot,
  Future<bool> Function(Finder, {bool last}) tap,
  Future<void> Function(double) scrollBy,
  List<String> problems,
  Future<void> Function() settle,
) async {
  final back = find.bySemanticsLabel('Back');
  Finder labelled(String text) => find.bySemanticsLabel(text);
  void has(String feature, Finder finder, {bool gone = false}) {
    if (finder.evaluate().isEmpty != gone) problems.add('failed: $feature');
  }

  Future<void> tab(String label) async {
    final folded = labelled('Show navigation').hitTestable();
    if (phone && folded.evaluate().isNotEmpty) await tap(folded);
    await tap(find.text(label), last: phone);
  }

  Future<void> name(String text, String button) async {
    await t.enterText(find.byType(EditableText).hitTestable().last, text);
    await t.pump(const Duration(milliseconds: 300));
    await tap(find.text(button), last: true);
  }

  // Opening the folded dock while the page still coasts keeps it open.
  if (phone) {
    final folded = labelled('Show navigation').hitTestable();
    await t.flingFrom(const Offset(240, 600), const Offset(0, -120), 1500);
    for (var i = 0; i < 20 && folded.evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    has('scrolling folds the dock', folded);
    final list = t.state<ScrollableState>(find.byType(Scrollable).hitTestable().first).position;
    await t.tap(folded);
    await t.pump(const Duration(milliseconds: 16));
    final before = list.pixels;
    await settle();
    if (list.pixels - before < 40) problems.add('the page stopped before the dock check: ${list.pixels - before}');
    has('dock stays open while the page coasts', folded, gone: true);
    await scrollBy(200);
    has('a new scroll folds the dock', folded);
    await scrollBy(-900);
    await scrollBy(-900);
    // A shorter screen, so that every page has something to scroll.
    final screen = t.view.physicalSize;
    t.view.physicalSize = Size(screen.width, 1240);
    await settle();
    for (final page in ['New', 'Radio', 'Library', 'Search']) {
      await tab(page);
      var scrolled = <ScrollPosition>[];
      // A page opened for the first time may still be loading.
      for (var i = 0; i < 5 && scrolled.isEmpty; i++) {
        await scrollBy(260);
        scrolled = t.stateList<ScrollableState>(find.byType(Scrollable).hitTestable())
            .map((s) => s.position).where((p) => p.axis == Axis.vertical && p.pixels > 40).toList();
      }
      if (scrolled.isEmpty) {
        problems.add('$page did not scroll');
        continue;
      }
      if (folded.evaluate().isNotEmpty) await tap(folded);
      await tap(find.text(page), last: true);
      await settle();
      if (scrolled.single.pixels != 0) problems.add('$page stayed at ${scrolled.single.pixels}');
    }
    t.view.physicalSize = screen;
    await settle();
    await tab('Home');
  }

  // Home: recently played as covers or a list.
  if (!phone) {
    await tap(labelled('Show as list'));
    has('recently played as a list', labelled('Show as covers'));
    await shot('80-home-list');
    await tap(labelled('Show as covers'));
  }

  // Radio: every way of browsing stations.
  await tab('Radio');
  await scrollBy(300);
  for (final (kind, station) in [('Mood', 'Happy'), ('Era', '90s'), ('Activity', 'Workout')]) {
    await tap(find.text(kind));
    has('radio by $kind', find.textContaining(station));
  }
  await shot('81-radio-activity');

  // Playlists: sort, size, layout, folders, imports.
  if (phone) {
    await tab('Library');
    await tap(find.text('Playlists'));
    await tap(labelled('Playlist options'));
    await shot('82-playlist-options');
    await tap(find.text('Sort by Alphabetical'));
    await tap(labelled('Playlist options'));
    await tap(find.text('View as Grid'));
    await shot('83-playlists-grid');
    await tap(labelled('Playlist options'));
    has('grid and list', find.text('View as List'));
    await tap(find.text('View as List'));
  } else {
    await tab('All Playlists');
    await tap(find.text('Recents'));
    await shot('82-playlist-options');
    await tap(find.text('Alphabetical'));
    has('playlist sort', find.text('Alphabetical'));
    await tap(find.text('Size: M'));
    await tap(find.text('L'));
    has('playlist size', find.text('Size: L'));
    await shot('83-playlists-grid');
    await tap(find.text('Alphabetical'));
    await tap(find.text('Custom Order'));
    has('reorder playlists', find.text('Reorder'));
  }
  final create = labelled(phone ? 'Create playlist or folder' : 'Create or import playlists');
  for (final (action, made) in [
    (phone ? 'Create New Folder' : 'New folder', 'Winter'),
    (phone ? 'Create New Playlist' : 'New playlist', 'Snow Day'),
  ]) {
    await tap(create);
    if (made == 'Winter') await shot('84-create-menu');
    await tap(find.text(action));
    if (made == 'Winter') await shot('85-new-folder');
    await name(made, 'Continue');
    has('$action makes $made', find.text(made));
  }
  for (final source in ['Spotify', 'YouTube']) {
    await tap(create);
    await tap(find.text('Import $source playlist'));
    has('$source import asks for a link', find.byType(EditableText).hitTestable());
    if (source == 'Spotify') await shot('86-import');
    if (source == 'Spotify') {
      await name('https://open.spotify.com/playlist/1234567890abcdefghijkl', 'Continue');
      await shot('86a-imported');
      final made = find.descendant(of: find.byType(LibraryScreen, skipOffstage: false),
          matching: find.text('Borrowed Mix', skipOffstage: false), skipOffstage: false);
      has('Spotify import', made);
    } else {
      await tap(find.text('Cancel'), last: true);
    }
  }
  await tap(find.descendant(of: find.byType(LibraryScreen), matching: find.text('Road Trips')), last: true);

  has('folder opens', find.descendant(of: find.byType(LibraryScreen), matching: find.text('Coast Highway')));
  if (!phone) has('folder shows only its playlists', find.descendant(of: find.byType(LibraryScreen), matching: find.text('Sunday Kitchen')), gone: true);
  await shot('87-folder');
  if (phone) {
    await tap(back, last: true);
    await tap(back, last: true);
  }

  // Artists: only the followed ones.
  if (phone) await tab('Library');
  await tap(find.text('Artists'));
  has('all artists', find.text('Mara Ellison'));
  await tap(labelled('Artist options'));
  await tap(find.text('Following only'));
  has('following only', find.text('Mara Ellison'), gone: true);
  await shot('88-following');
  if (phone) {
    await tap(back);
    // Select several songs at once.
    await tap(find.text('Songs'));
    await tap(find.text('Select'));
    await tap(find.text('Afterimage'));
    await tap(find.text('Blue Hour'));
    has('select mode', find.textContaining('2'));
    await shot('89-select');
    await tap(find.text('Cancel'));
    await tap(back);
  }

  // Search: sources, a genre and a catalog playlist.
  await tab('Search');
  await tap(find.text('Pop'));
  await shot('90-genre');
  await t.enterText(find.byType(EditableText).hitTestable().first, 'paper');
  await t.pump(const Duration(milliseconds: 600));
  await t.testTextInput.receiveAction(TextInputAction.search);
  await tap(find.bySemanticsLabel(RegExp('^Search songs in ')));
  has('source picker', find.text('Home Server'));
  await shot('91-sources');
  await tap(find.text('Apple Music'), last: true);
  has('source is picked', labelled('Search songs in Apple Music'));
  Future<void> chip(String kind, double drag) async {
    Finder inSearch(String text) =>
        find.descendant(of: find.byType(SearchScreen), matching: find.text(text));
    for (var i = 0; i < 4 && inSearch(kind).evaluate().isEmpty; i++) {
      await t.drag(inSearch('Songs').first, Offset(drag, 0), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 600));
    }
    // Section titles share these names; the filter comes first.
    await t.ensureVisible(inSearch(kind).first);
    await t.pump(const Duration(milliseconds: 600));
    await tap(inSearch(kind));
  }
  if (phone) await t.drag(find.text('Songs').hitTestable().first, const Offset(-200, 0));
  await chip('Playlists', -200);
  await tap(find.text('Alternative Essentials'));
  await shot('92-catalog-playlist');
  await tap(find.bySemanticsLabel(RegExp('^(Add|Queue).*([Qq]ueue|album)\$')));
  await tap(back, last: true);

  // Album: search inside it on desktop, share and add.
  await chip('Albums', -200);
  await tap(find.text('Slow Weather'));
  has('album has its songs', find.text('Northbound'));
  if (!phone) {
    await t.enterText(find.byType(EditableText).hitTestable().last, 'paper');
    await t.pump(const Duration(milliseconds: 500));
    has('find in album', find.text('Northbound').hitTestable(), gone: true);
    await shot('93-find-in-album');
  }
  await tap(find.text('Juniper Vale'));
  final unfollow = labelled('Unfollow artist').evaluate().isNotEmpty;
  await tap(labelled(unfollow ? 'Unfollow artist' : 'Follow artist'));
  has('follow artist', labelled(unfollow ? 'Follow artist' : 'Unfollow artist'));
  await shot('94-artist');
  await tap(back, last: true);
  await tap(back, last: true);

  // Player: queue options, sound, sessions, artwork and the clean view.
  await tap(find.bySemanticsLabel(RegExp('^Open Now Playing')));
  await tap(labelled('Queue'), last: true);
  if (phone) {
    await tap(labelled('History'));
    has('history', find.text('Recently Played'));
    await shot('95-history');
    await tap(labelled('History'));
  } else {
    has('keep playing', find.text('AutoPlay'));
    await tap(find.text('AutoPlay'));
    await scrollBy(400);
    await shot('95-history');
  }
  has('queued playlist', find.text('Blue Hour', skipOffstage: false).evaluate().isEmpty ? find.text('Glass Harbor') : find.text('Blue Hour', skipOffstage: false));
  await tap(labelled(phone ? 'Audio Output' : 'Audio output'), last: true);
  await tap(find.text('Start a Jam'));
  has('create a session', find.text('Create Jam'));
  has('join a session', find.text('Join Jam'));
  await shot('96-listen-together');
  Future<void> bring(Finder finder) async {
    // Lower rows are built as they come into view.
    for (var i = 0; i < 16 && finder.hitTestable().evaluate().isEmpty; i++) {
      await t.dragFrom(Offset(phone ? 200 : 1080, phone ? 700 : 600), const Offset(0, -160));
      await t.pump(const Duration(milliseconds: 300));
    }
    if (finder.evaluate().isEmpty) return problems.add('missing: $finder');
  }

  await bring(find.text('Audio Pipeline'));
  await tap(find.text('Audio Pipeline'));
  await bring(find.text('Off · Enable'));
  await tap(find.text('Off · Enable'));
  has('equalizer', find.text('On · Disable'));
  has('equalizer bands', find.text('16k'));
  await shot('97-equalizer');
  for (final feature in ['Volume normalization', 'Spatial stereo', 'Crossfade']) {
    has(feature, find.text(feature));
  }
  await bring(find.text('Crossfade'));
  await shot('98-pipeline');
  for (var i = 0; i < 12 && find.text('Done').hitTestable().evaluate().isEmpty; i++) {
    await t.dragFrom(Offset(phone ? 200 : 1080, 300), const Offset(0, 200));
    await t.pump(const Duration(milliseconds: 400));
  }
  await tap(find.text('Done'));
  if (phone) {
    await tap(labelled('Queue'), last: true);
    await t.tapAt(const Offset(200, 260));
    await t.pump(const Duration(milliseconds: 500));
    has('clean view', find.byKey(const ValueKey('clean-player')));
    await shot('99-clean-player');
    await t.tapAt(const Offset(200, 260));
    await settle();
  } else {
    await tap(labelled('Artwork settings'));
    await tap(find.text('Disable animated artwork'));
    await tap(labelled('Artwork settings'));
    has('animated artwork switch', find.text('Enable animated artwork'));
    await shot('99-artwork');
    await t.tapAt(const Offset(500, 500));
    await t.pump(const Duration(milliseconds: 400));
    has('listen together button', labelled('Listen together'));
  }
  await tap(labelled('Minimize player'));

  // Download a song, then find it under Downloaded.
  Future<void> openMenu(String title) async {
    final row = find.text(title).hitTestable();
    if (row.evaluate().isEmpty) return problems.add('missing: $title');
    if (phone) {
      await t.longPress(row.first);
    } else {
      await t.tap(row.first, buttons: kSecondaryButton);
    }
    await t.pump(const Duration(milliseconds: 600));
  }

  if (phone) {
    await tab('Library');
    await tap(find.text('Songs'));
  } else {
    await tap(find.descendant(of: find.byType(DesktopSidebar), matching: find.text('Songs')));
  }
  for (final title in ['Afterimage', 'Blue Hour']) {
    await openMenu(title);
    await tap(find.text('Download'), last: true);
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tapAt(phone ? const Offset(200, 30) : const Offset(1100, 40));
    await t.pump(const Duration(milliseconds: 600));
  }
  if (!phone) {
    await openMenu('Glass Harbor');
    await tap(find.text('Add to playlist'), last: true);
    has('add to playlist menu', find.text('Sunday Kitchen'));
    await shot('100-add-to-playlist');
  }
  if (phone) await tap(back, last: true);
  await tap(find.text('Downloaded'));
  if (!phone) has('menus close from the sidebar', find.text('Play Next'), gone: true);
  has('downloaded songs are listed', find.text('Afterimage'));
  await shot('101-downloaded');
  if (phone) {
    await tap(back, last: true);
    await tab('Home');
  }
  await tap(find.bySemanticsLabel(RegExp('^Account settings')));
  await tap(find.text('Connections'));
  has('Last.fm account', find.textContaining('samrivers'));
  await shot('102-lastfm');
}
