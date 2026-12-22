import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:miniaudio_player/miniaudio_player.dart' show VisualizerData;
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/lyrics_appearance.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/widgets/karaoke_lyrics.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ClockPlayer extends OrchidAudioPlayer {
  Duration time = Duration.zero;
  bool playingNow = false;
  final frames = StreamController<VisualizerData>.broadcast();

  @override
  Duration get position => time;

  @override
  bool get playing => playingNow;

  @override
  Stream<VisualizerData> get visualizerStream => frames.stream;

  @override
  Future<void> dispose() async {
    await frames.close();
    await super.dispose();
  }
}

void main() {
  test('lyrics follow the new vocal even while the previous note is held', () {
    const result = LyricsResult(lines: [
      LyricLine(start: 1, end: 7),
      LyricLine(start: 4, end: 6),
    ]);
    expect(result.lineIndexAt(0), -1);
    expect(result.lineIndexAt(3.99), 0);
    expect(result.lineIndexAt(4), 1);
    expect(result.lineIndexAt(6.5), 1);
  });

  test('lyrics timing supports both earlier and later presentation', () {
    final settings = LyricsAppearance.instance;
    final initial = settings.timingLeadMs;
    addTearDown(() => settings.timingLeadMs = initial);
    settings.timingLeadMs = 150;
    expect(settings.lyricTime(const Duration(seconds: 1)), 1.15);
    settings.timingLeadMs = -250;
    expect(settings.lyricTime(const Duration(seconds: 1)), 0.75);
  });

  for (final simple in [true, false]) {
    testWidgets('half-sung syllables are half lit in ${simple ? 'simple' : 'karaoke'} mode',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = LyricsAppearance.instance;
      await settings.load();
      final oldSimple = settings.simpleMode;
      final oldLead = settings.timingLeadMs;
      addTearDown(() {
        settings.simpleMode = oldSimple;
        settings.timingLeadMs = oldLead;
      });
      settings.simpleMode = simple;
      settings.timingLeadMs = 0;
      final player = _ClockPlayer()..time = const Duration(milliseconds: 200);
      addTearDown(player.dispose);
      const result = LyricsResult(hasSync: true, lines: [
        LyricLine(start: 0, end: .4, lead: [
          LyricSyllable(text: 'Beat', start: 0, end: .4),
        ]),
      ]);
      await tester.pumpWidget(ShadcnApp(home: Scaffold(
        child: KaraokeLyrics(player: player, lyrics: result),
      )));
      final mask = tester.widget<ShaderMask>(find.ancestor(
          of: find.text('Beat '), matching: find.byType(ShaderMask)).first);
      // Sample the actual mask without depending on the platform font.
      await tester.runAsync(() async {
        const bounds = ui.Rect.fromLTWH(0, 0, 101, 1);
        final recorder = ui.PictureRecorder();
        final shader = mask.shaderCallback(bounds);
        ui.Canvas(recorder).drawRect(bounds, ui.Paint()..shader = shader);
        final picture = recorder.endRecording();
        final image = await picture.toImage(101, 1);
        final pixels = (await image.toByteData())!;
        final center = pixels.getUint8(50 * 4 + 3);
        final average = (pixels.getUint8(3) + pixels.getUint8(100 * 4 + 3)) / 2;
        expect(center, closeTo(average, 2));
        expect(pixels.getUint8(3), greaterThan(pixels.getUint8(100 * 4 + 3)));
        image.dispose();
        picture.dispose();
        shader.dispose();
      });
    });
  }

  testWidgets('interlude dots react to local audio and stop pulsing on pause',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = _ClockPlayer()
      ..time = const Duration(seconds: 1)
      ..playingNow = true;
    addTearDown(player.dispose);
    const lyrics = LyricsResult(hasSync: true, lines: [
      LyricLine(start: 0, end: 6, isInterlude: true, interludeDots: [
        LyricSyllable(text: '•', start: 0, end: 2),
        LyricSyllable(text: '•', start: 2, end: 4),
        LyricSyllable(text: '•', start: 4, end: 5.5),
      ]),
      LyricLine(start: 6, end: 8, plainText: 'First lyric'),
    ]);
    await tester.pumpWidget(ShadcnApp(
        home: Scaffold(
      child: KaraokeLyrics(player: player, lyrics: lyrics),
    )));
    final dots = find
        .ancestor(of: find.text('•').first, matching: find.byType(Row))
        .first;
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(player.frames.hasListener, isTrue);
    final restingWidth = tester.getRect(dots).width;
    player.frames.add(VisualizerData.empty());
    await tester.pump();
    player.frames.add(const VisualizerData(
      bands: [0.3, 0.6, 0.4],
      rms: 0.4,
      peak: 0.6,
      left: 0.4,
      right: 0.4,
    ));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(dots).width, greaterThan(restingWidth * 1.05));
    player.playingNow = false;
    await tester.pump(const Duration(milliseconds: 16));
    expect(
        tester.getRect(dots).width, closeTo(restingWidth, restingWidth * 0.02));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(player.frames.hasListener, isFalse);
  });

  testWidgets('consecutive lyric changes never scroll back toward the top',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = _ClockPlayer()..time = const Duration(milliseconds: 10025);
    addTearDown(player.dispose);
    final lyrics = LyricsResult(
      hasSync: true,
      lines: List.generate(
          150,
          (i) => LyricLine(
                start: i * 0.2,
                end: (i + 1) * 0.2,
                plainText: i.isOdd
                    ? 'Lyric $i with a few extra words to wrap'
                    : 'Lyric $i',
              )),
    );
    await tester.pumpWidget(ShadcnApp(
        home: Scaffold(
            child: Center(
      child: SizedBox(
          width: 320,
          height: 220,
          child: KaraokeLyrics(player: player, lyrics: lyrics)),
    ))));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final viewport = find.byType(SuperListView);
    final scroll = tester.widget<SuperListView>(viewport).controller!;
    final start = scroll.offset;
    expect(start, greaterThan(500));
    var previous = start;
    // Retarget before each 320 ms animation can complete.
    for (var i = 0; i < 40; i++) {
      player.time += const Duration(milliseconds: 40);
      await tester.pump(const Duration(milliseconds: 40));
      expect(scroll.offset, greaterThanOrEqualTo(previous - 0.5));
      expect(find.text('Lyric 0'), findsNothing);
      previous = scroll.offset;
    }
    expect(previous, greaterThan(start + 100));
    expect(
        tester
            .getRect(viewport)
            .contains(tester.getCenter(find.text('Lyric 58'))),
        isTrue);
  });
  testWidgets('lyrics follow a seek to a line outside the built viewport',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = _ClockPlayer();
    addTearDown(player.dispose);
    final lyrics = LyricsResult(
        hasSync: true,
        lines: List.generate(
            150,
            (i) => LyricLine(
                start: i * 2.0,
                end: i * 2.0 + 2,
                plainText: 'Lyric number $i')));
    await tester.pumpWidget(ShadcnApp(
        home: Scaffold(
            child: Center(
                child: SizedBox(
      width: 320,
      height: 220,
      child: KaraokeLyrics(player: player, lyrics: lyrics),
    )))));
    final viewport = find.byType(SuperListView);
    expect(find.text('Lyric number 100'), findsNothing);
    player.playingNow = true;
    player.time = const Duration(seconds: 201);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final line = find.text('Lyric number 100');
    expect(line, findsOneWidget);
    expect(tester.getRect(viewport).contains(tester.getCenter(line)), isTrue);

    // Line-only providers should highlight all words at the same size.
    expect(find.ancestor(of: line, matching: find.byType(AnimatedScale)),
        findsNothing);
    // The viewport fades its edges. A line-only lyric must still have no
    // word-fill shader anywhere between the scrolling list and its text.
    final rowMasks = find.descendant(
        of: viewport, matching: find.byType(ShaderMask));
    expect(find.ancestor(of: line, matching: rowMasks), findsNothing);

    await tester.drag(viewport, const Offset(0, -85));
    await tester.pump(const Duration(milliseconds: 300));
    player.time = const Duration(seconds: 241);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Lyric number 120'), findsNothing,
        reason: 'manual scrolling should briefly suspend follow');
    await tester.pump(const Duration(seconds: 5));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final resumedLine = find.text('Lyric number 120');
    expect(resumedLine, findsOneWidget);
    expect(tester.getRect(viewport).contains(tester.getCenter(resumedLine)),
        isTrue);
  });
}
