import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miniaudio_player/miniaudio_player.dart' as mini;
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/services/spatial_audio.dart';
import 'package:orchid/widgets/spatial_audio_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('missing and unrecognized spatial preferences bypass stereo DSP', () {
    for (final value in [null, true, 'unknown']) {
      expect(SpatialAudioMode.fromPreference(value), SpatialAudioMode.off);
    }
    for (final mode in SpatialAudioMode.values) {
      expect(SpatialAudioMode.fromPreference(mode.name), mode);
    }
  });

  test('switching presets resets the previous mode on both decks', () async {
    final engine = mini.MiniaudioEngine<String>();
    addTearDown(engine.dispose);
    await SpatialAudioMode.headphones.apply(engine);
    expect(engine.state.crossfeed, mini.CrossfeedMode.moffatBauer);
    expect(engine.state.spatializerEnabled, isFalse);
    await SpatialAudioMode.wide.apply(engine);
    expect(engine.state.crossfeed, mini.CrossfeedMode.off);
    expect(engine.state.spatializerEnabled, isTrue);
    expect(engine.state.spatializerWidth, 1.25);
    await SpatialAudioMode.off.apply(engine);
    expect(engine.state.crossfeed, mini.CrossfeedMode.off);
    expect(engine.state.spatializerEnabled, isFalse);
    expect(engine.state.spatializerWidth, 1);
  });

  testWidgets(
      'spatial stereo presets fit narrow phones and describe the selection',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var selection = SpatialAudioMode.off;
    await tester.pumpWidget(ShadcnApp(
        home: Scaffold(
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: StatefulBuilder(
                    builder: (context, setState) => SpatialAudioControls(
                        mode: selection,
                        onChanged: (mode) =>
                            setState(() => selection = mode)))))));
    for (final mode in [
      SpatialAudioMode.headphones,
      SpatialAudioMode.wide,
      SpatialAudioMode.off
    ]) {
      await tester.tap(find.text(mode.label));
      await tester.pump();
      expect(selection, mode);
      expect(find.text(mode.description), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  test('spatial stereo persists locally and restores after a new session',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = PlayerService(addonService: AddonService());
    addTearDown(service.dispose);
    expect(service.pipelineLabel, 'Untouched');
    await service.setSpatialMode(SpatialAudioMode.headphones);
    expect(service.pipelineLabel, 'Spatial stereo (Headphones)');
    final restored = PlayerService(addonService: AddonService());
    addTearDown(restored.dispose);
    final ready = Completer<void>();
    restored.addListener(() {
      if (!ready.isCompleted &&
          restored.spatialMode == SpatialAudioMode.headphones) {
        ready.complete();
      }
    });
    await ready.future.timeout(const Duration(seconds: 4));
    expect(restored.pipelineLabel, service.pipelineLabel);
    await restored.setSpatialMode(SpatialAudioMode.off);
    expect(restored.pipelineLabel, 'Untouched');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('orchid_spatial_stereo'), 'off');
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));

  test('native stereo DSP changes right-channel energy on a left-only signal',
      () async {
    final dir = await Directory.systemTemp.createTemp('orchid-spatial');
    final player = OrchidAudioPlayer();
    try {
      final wav =
          await File('${dir.path}/left.wav').writeAsBytes(_leftOnlyTone());
      await player.setSpatialMode(SpatialAudioMode.headphones);
      await player.openTrack(wav.path, 'left');
      await player.setVolume(0.05);
      await player.play();
      Future<double> channelRatio() async {
        final frame = await player.visualizerStream
            .firstWhere((v) => v.left > 0)
            .timeout(const Duration(seconds: 2));
        return frame.right / frame.left;
      }

      // Headphones mixes filtered left-channel content into the right ear.
      expect(await channelRatio(), greaterThan(0.15));
      await player.setSpatialMode(SpatialAudioMode.wide);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      // With a silent right input, 1.25x mid/side width yields 0.125 / 1.125.
      expect(await channelRatio(), closeTo(1 / 9, 0.015));
      await player.setSpatialMode(SpatialAudioMode.off);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await channelRatio(), closeTo(0, 0.001));
    } finally {
      await player.dispose();
      await dir.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));
}

Uint8List _leftOnlyTone() {
  const sampleRate = 44100;
  const frames = sampleRate * 4;
  final wav = ByteData(44 + frames * 4);
  void label(int offset, String text) =>
      wav.buffer.asUint8List().setAll(offset, text.codeUnits);
  label(0, 'RIFF');
  wav.setUint32(4, wav.lengthInBytes - 8, Endian.little);
  label(8, 'WAVEfmt ');
  wav.setUint32(16, 16, Endian.little);
  wav.setUint16(20, 1, Endian.little);
  wav.setUint16(22, 2, Endian.little);
  wav.setUint32(24, sampleRate, Endian.little);
  wav.setUint32(28, sampleRate * 4, Endian.little);
  wav.setUint16(32, 4, Endian.little);
  wav.setUint16(34, 16, Endian.little);
  label(36, 'data');
  wav.setUint32(40, wav.lengthInBytes - 44, Endian.little);
  for (var i = 0; i < frames; ++i) {
    wav.setInt16(44 + i * 4,
        (1024 * sin(2 * pi * 220 * i / sampleRate)).round(), Endian.little);
  }
  return wav.buffer.asUint8List();
}
