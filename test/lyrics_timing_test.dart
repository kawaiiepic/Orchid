import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/full_player_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/downloads.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/stereo_tone.dart';

const track = TrackResult(
    id: 't',
    title: 'Test',
    artist: 'Artist',
    sourceId: 'orchid-download',
    sourceName: 'Downloads',
    spotifyTrackId: '69kOkLUCkxIZYexIgSG8rq',
    artworkUrl: 'https://example.invalid/art.png');

class _LocalCover extends Downloads {
  @override
  File? artworkFor(SavedSong song) => File('assets/branding/orchid_icon.png');
}

void main() {
  test('synced lyrics appear before a slow provider and can upgrade to karaoke',
      () async {
    final slow = Completer<http.Response>();
    final service = LyricsService(client: MockClient((request) async {
      if (request.url.host == 'lrclib.net') {
        return http.Response(
            jsonEncode({'syncedLyrics': '[00:00.40]First line'}), 200);
      }
      return slow.future;
    }));
    final early = Completer<LyricsResult>();
    final result = service.fetchFor(track, onSynced: early.complete);
    final lines = await early.future.timeout(const Duration(seconds: 1));
    expect(lines.lineAt(.4)?.text, 'First line');
    slow.complete(http.Response(
        jsonEncode({
          'Body': {
            'Type': 'Syllable',
            'Content': [
              {
                'Type': 'Vocal',
                'Lead': {
                  'Syllables': [
                    {'StartTime': .4, 'EndTime': .75, 'Text': 'First'},
                    {'StartTime': .75, 'EndTime': 1.1, 'Text': 'line'},
                  ]
                }
              }
            ],
          }
        }),
        200));
    final finalLyrics = await result;
    expect(finalLyrics?.hasSyllables, isTrue);
    expect(finalLyrics?.lineAt(.76)?.activeLeadIndex(.76), 1);
  });

  test(
      'LRC timing retains decimal precision, repeated lines and signed offsets',
      () async {
    final service = LyricsService(
        client: MockClient((_) async => http.Response(
            jsonEncode([
              {
                'trackName': 'One',
                'artistName': 'Artist',
                'syncedLyrics':
                    '[offset:+200]\n[00:00.5][00:02.50]Repeat\n[00:03.1234]Last'
              },
              {
                'trackName': 'Two',
                'artistName': 'Artist',
                'syncedLyrics': '[offset:-300]\n[00:00,75]Later'
              },
            ]),
            200)));
    final found = await service.searchLyrics(title: 'One');
    final first = found.first.lyrics;
    expect(first.lines.first.start, closeTo(.3, .00001));
    expect(first.lines[1].start, closeTo(2.3, .00001));
    expect(first.lines[1].text, 'Repeat');
    expect(first.lines.last.start, closeTo(2.9234, .00001));
    expect(found.last.lyrics.lines.first.start, closeTo(1.05, .00001));
  });

  testWidgets('offline Now Playing uses the downloaded cover and backdrop',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final addons = AddonService(downloads: _LocalCover())
      ..configure(OrchidAccount());
    final player = PlayerService(addonService: addons)..addToQueue(track);
    addTearDown(player.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ShadcnApp(home: FullPlayerScreen(player: player)));
    await tester.pump();
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Image && w.image is FileImage),
        findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  test(
      'native lyric clock interpolates bounded positions and freezes when paused',
      () async {
    final dir = await Directory.systemTemp.createTemp('orchid-clock');
    final player = OrchidAudioPlayer();
    try {
      final file =
          await File('${dir.path}/tone.wav').writeAsBytes(leftOnlyTone());
      await player.openTrack(file.path, 'tone');
      await player.setVolume(0);
      await player.play();
      await player.positionStream
          .firstWhere((p) => p.inMilliseconds > 100)
          .timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final lead = player.lyricPosition - player.position;
      expect(lead.inMicroseconds, inInclusiveRange(1, 120000));
      await player.pause();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(player.lyricPosition, player.position);
      await player.seek(const Duration(seconds: 2));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(player.lyricPosition.inMilliseconds, closeTo(2000, 50));
    } finally {
      await player.dispose();
      await dir.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));
}
