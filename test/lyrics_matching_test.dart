import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

TrackResult song({String title = 'Get Lucky', String artist = 'Daft Punk',
        int? duration = 369, String? spotify, String? id, String source = 'test'}) =>
    TrackResult(id: id ?? title, title: title, artist: artist, duration: duration,
        spotifyTrackId: spotify, sourceId: source, sourceName: 'Test');

Map<String, Object?> row(num? duration, String text,
        {String title = 'Get Lucky', String artist = 'Daft Punk',
        String? album, bool synced = true}) =>
    {
      'trackName': title, 'artistName': artist, 'albumName': album,
      'duration': duration, 'plainLyrics': text,
      if (synced) 'syncedLyrics': '[00:10.00]$text',
    };

http.Response reply(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

/// LRCLIB as it behaves: with a duration it only answers within 2 seconds,
/// without one it returns whichever version it likes (here, the first).
MockClient provider(List<Map<String, Object?>> rows,
        {List<Map<String, Object?>> spicy = const [],
        Set<String> missing = const {},
        List<Uri>? requests}) =>
    MockClient((request) async {
      final url = request.url;
      requests?.add(url);
      if (url.path == '/api/get') {
        final wanted = int.tryParse(url.queryParameters['duration'] ?? '');
        for (final r in rows) {
          final d = r['duration'] as num?;
          if (wanted == null || (d != null && (d - wanted).abs() <= 2)) {
            return reply(r);
          }
        }
        return reply({}, 404);
      }
      if (url.path == '/api/search') return reply(rows);
      expect(url.host, isNot(contains('spotify')));
      if (url.path == '/v1/tracks/search') {
        return reply({'Body': {'results': spicy}});
      }
      if (missing.contains(url.pathSegments.last)) return reply({}, 404);
      if (url.host == 'api.spicylyrics.org') {
        return reply({'Body': {'Type': 'Line', 'Content': [
          {'Text': url.pathSegments.last, 'StartTime': 1, 'EndTime': 2},
        ]}});
      }
      return reply({}, 404);
    });

Map<String, Object?> hit(String id, num seconds,
        {String title = 'Get Lucky', String tier = 'exact'}) =>
    {'id': id, 'ids': {'apple_music': '$id-apple'}, 'title': title,
      'artists': ['Daft Punk'], 'duration': seconds, 'tier': tier};

class _Player extends OrchidAudioPlayer {
  final lengths = StreamController<Duration?>.broadcast();
  Duration? length;
  void report(int seconds) =>
      lengths.add(length = Duration(seconds: seconds));
  @override
  Duration? get duration => length;
  @override
  Stream<Duration?> get durationStream => lengths.stream;
  @override
  Future<void> openTrack(String url, String key) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> setVolume(double v) async {}
  @override
  Future<void> setCrossfade(Duration v) async {}
  @override
  Future<void> setNormalization(bool value) async {}
  @override
  Future<void> dispose() async {
    await lengths.close();
    await super.dispose();
  }
}

class _Source extends AddonService {
  _Source(this.quality);
  final String? quality;
  @override
  Future<StreamInfo> resolvePlayback(
          TrackResult track, List<InstalledAddon> addons) async =>
      StreamInfo(url: 'https://example.invalid/a.m4a', quality: quality);
}

void main() {
  test('an album track does not get the timing of its radio edit', () async {
    final service = LyricsService(client: provider(
        [row(248, 'Radio edit'), row(367, 'Album version')]));
    final result = await service.fetchFor(song());
    expect(result?.hasSync, isTrue);
    expect(result?.displayText, 'Album version');
  });

  test('the length of the playing audio wins over the catalog length', () async {
    final service = LyricsService(client: provider(
        [row(367, 'Album version'), row(248, 'Radio edit')]));
    final result = await service.fetchFor(song(), audioSeconds: 248);
    expect(result?.displayText, 'Radio edit');
  });

  test('timing for another version is dropped but the words are kept', () async {
    final service = LyricsService(client: provider([row(248, 'Radio edit')]));
    final result = await service.fetchFor(song());
    expect(result?.hasSync, isFalse);
    expect(result?.lines, isEmpty);
    expect(result?.displayText, 'Radio edit');
  });

  test('a synced version beats an unsynced exact match and a matching album',
      () async {
    final service = LyricsService(client: provider([
      row(369, 'Plain', album: 'Album', synced: false),
      row(371, 'Synced', album: 'Other'),
    ]));
    final result = await service.fetchFor(song());
    expect(result?.hasSync, isTrue);
    expect(result?.displayText, 'Synced');
  });

  test('titles in any script are compared, and guest credits are ignored',
      () async {
    final other = LyricsService(client: provider(
        [row(220, 'Wrong song', title: '夜に駆ける', artist: 'YOASOBI')]));
    expect(await other.fetchFor(
        song(title: 'アイドル', artist: 'YOASOBI', duration: 213)), isNull);

    final guest = LyricsService(client: provider([row(364, 'Matched')]));
    final result = await guest.fetchFor(song(
        title: 'Get Lucky (feat. Pharrell Williams) [2013 Remaster]',
        artist: 'Daft Punk & Pharrell Williams'));
    expect(result?.displayText, 'Matched');
    expect(await guest.fetchFor(song(title: 'Get Lucky (Live)')), isNull);
  });

  test('karaoke search accepts only the same recording', () async {
    final service = LyricsService(client: provider([], spicy: [
      hit('cover', 369, tier: 'other_artist'),
      hit('drumless', 369, title: 'Get Lucky (Drumless Edition)', tier: 'version'),
      hit('edit', 247.6, title: 'Get Lucky (Radio Edit) [feat. X]', tier: 'version'),
      hit('album', 369.6),
    ]));
    expect((await service.fetchFor(song()))?.displayText, 'album');
    expect((await service.fetchFor(song(), audioSeconds: 248))?.displayText,
        'edit');
    expect(await service.fetchFor(song(duration: 300)), isNull);
  });

  test('an Apple Music ID finds karaoke lyrics without a search', () async {
    final requests = <Uri>[];
    final service = LyricsService(client: provider([], requests: requests));
    final track = song(id: '617154366', source: 'apple-music');
    expect((await service.fetchFor(track))?.displayText, '617154366');
    expect(requests.where((u) => u.path.endsWith('/tracks/search')), isEmpty);
    // Digits from any other source are not an Apple Music ID.
    expect(await service.fetchFor(song(id: '617154366')), isNull);
  });

  test('a release without lyrics falls back to another release', () async {
    final service = LyricsService(client: provider([],
        missing: {'1'}, spicy: [hit('other', 369)]));
    expect((await service.fetchFor(song(id: '1', source: 'itunes')))
        ?.displayText, 'other');
  });

  test('a supplied Spotify ID is not trusted for audio of another length',
      () async {
    const id = '69kOkLUCkxIZYexIgSG8rq';
    final service = LyricsService(client: provider([row(248, 'Radio edit')]));
    final track = song(spotify: id);
    expect((await service.fetchFor(track, audioSeconds: 369))?.displayText, id);
    expect((await service.fetchFor(track, audioSeconds: 248))?.displayText,
        'Radio edit');
  });

  test('word stamps in enhanced LRC are not shown as text', () async {
    final service = LyricsService(client: provider([
      {...row(369, 'x'), 'syncedLyrics': '[00:10.00]<00:10.00> One <00:10.50> two'},
    ]));
    expect((await service.fetchFor(song()))?.lines.last.text, 'One two');
  });

  group('while playing', () {
    late _Player audio;
    late PlayerService player;
    Future<void> play(String? quality, List<Uri> requests) async {
      SharedPreferences.setMockInitialValues({});
      audio = _Player();
      player = PlayerService(
        player: audio,
        addonService: _Source(quality),
        lyricsService: LyricsService(client: provider(
            [row(367, 'Album version'), row(248, 'Radio edit')],
            requests: requests)),
      )..keepPlaying = false;
      addTearDown(player.dispose);
      await player.playTrack(song());
      await pumpEventQueue();
    }

    test('lyrics switch to the version the source actually streams', () async {
      await play('flac', []);
      expect(player.lyrics?.displayText, 'Album version');
      audio.report(248);
      await pumpEventQueue();
      expect(player.lyrics?.displayText, 'Radio edit');
      expect(player.lyrics?.hasSync, isTrue);
    });

    test('a matching length does not ask the providers again', () async {
      final requests = <Uri>[];
      await play('flac', requests);
      final before = requests.length;
      audio.report(368);
      await pumpEventQueue();
      expect(requests, hasLength(before));
      expect(player.lyrics?.hasSync, isTrue);
    });

    test('a preview clip shows the words without false timing', () async {
      await play('preview', []);
      audio.report(30);
      await pumpEventQueue();
      expect(player.lyrics?.displayText, 'Album version');
      expect(player.lyrics?.hasSync, isFalse);
    });
  });
}
