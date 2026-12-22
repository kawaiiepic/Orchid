import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/playback_failure.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/stereo_tone.dart';

const _song = TrackResult(
    id: 'old',
    title: 'Old song',
    artist: 'Artist',
    sourceId: 'test',
    sourceName: 'Test');
const _radio = TrackResult(
    id: 'station',
    title: 'New song',
    artist: 'Another artist',
    sourceId: 'orchid-radio',
    sourceName: 'Radio');

class _Source extends AddonService {
  final lookup = Completer<List<TrackResult>>();
  int calls = 0;
  @override
  Future<List<TrackResult>> search(List<InstalledAddon> addons, String query) {
    calls++;
    return lookup.future;
  }

  @override
  Future<StreamInfo> resolvePlayback(
          TrackResult track, List<InstalledAddon> addons) async =>
      throw const PlaybackFailure('Track unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final next in [false, true]) {
    test('first ${next ? 'Play Next' : 'Add to Queue'} stages a paused song',
        () async {
      final player = PlayerService(addonService: _Source());
      addTearDown(player.dispose);
      (next ? player.addNextToQueue : player.addToQueue)(_song);
      expect(player.current, _song);
      expect(player.queue, [_song]);
      expect(player.queueIndex, 0);
      expect(player.player.playing, isFalse);
      expect(player.resolving, isFalse);
      expect(player.error, isNull);
      player.addNextToQueue(_radio);
      expect(player.queue, [_song, _radio]);
      await player.togglePlayPause();
      expect(player.error, 'Track unavailable');
    });
  }

  test('a skip waits for the pending station batch without requesting twice',
      () async {
    final source = _Source();
    final player = PlayerService(addonService: source)
      ..current = _song
      ..queue = [_song]
      ..queueIndex = 0;
    addTearDown(player.dispose);
    var calls = 0;
    player.radioNextBatch = () {
      calls++;
      return source.lookup.future;
    };
    final a = player.playNext();
    var finished = false;
    final b = player.playNext().whenComplete(() => finished = true);
    final attempts = Future.wait([a, b]);
    await pumpEventQueue();
    expect(finished, isFalse);
    expect(calls, 1);
    final result = expectLater(attempts, throwsA(isA<PlaybackFailure>()));
    source.lookup.complete([_radio]);
    await result;
    expect(player.current, _radio);
    expect(player.queueIndex, 1);
    expect(calls, 1);
  });

  test('concurrent recommendation requests cannot repopulate a cleared session',
      () async {
    final source = _Source();
    final player = PlayerService(addonService: source)..current = _song;
    addTearDown(player.dispose);
    final first = player.prepareRecommendations();
    final second = player.prepareRecommendations(refresh: true);
    player.clearSession();
    source.lookup.complete([_radio]);
    await Future.wait([first, second]);
    expect(source.calls, 1);
    expect(player.current, isNull);
    expect(player.recommendations, isEmpty);
    expect(player.recommendationsLoading, isFalse);
  });

  test(
      'a failed station leaves no callback or recommendations from the previous track',
      () async {
    final source = _Source();
    final player = PlayerService(addonService: source)..current = _song;
    addTearDown(player.dispose);
    final old = player.prepareRecommendations();
    await expectLater(player.startRadio([_radio], () async => [_song]),
        throwsA(isA<PlaybackFailure>()));
    source.lookup.complete([_song]);
    await old;
    expect(player.radioNextBatch, isNull);
    expect(player.radioLoading, isFalse);
    expect(player.current, _radio);
    expect(player.error, 'Track unavailable');
    expect(player.recommendations, isEmpty);
  });

  test(
      'failed replacement stops the old track and invalidates the prepared deck',
      () async {
    final temp = await Directory.systemTemp.createTemp('orchid-replacement');
    final service = PlayerService(addonService: _Source())..current = _song;
    final audio = service.player;
    try {
      final wav =
          await File('${temp.path}/track.wav').writeAsBytes(leftOnlyTone());
      await audio.openTrack(wav.path, 'test|old');
      await audio.setVolume(0);
      await audio.play();
      await audio.preloadNext(wav.path, 'test|next');
      expect(audio.playing, isTrue);
      expect(audio.canAdvanceTo('test|next'), isTrue);
      await expectLater(
          service.playTrack(_radio), throwsA(isA<PlaybackFailure>()));
      expect(audio.playing, isFalse);
      expect(audio.canAdvanceTo('test|next'), isFalse);
      expect(audio.position, Duration.zero);
      expect(service.error, 'Track unavailable');
    } finally {
      service.dispose();
      await temp.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));
}
