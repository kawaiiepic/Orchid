import 'package:flutter/material.dart' as material;
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/lyrics_appearance.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/orchid_audio_handler.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/baked_blur.dart';
import 'package:orchid/widgets/karaoke_lyrics.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

class _Clock extends OrchidAudioPlayer {
  final positions = StreamController<Duration>.broadcast(sync: true);
  Duration time = Duration.zero;
  bool running = false;
  @override
  Duration get position => time;
  @override
  bool get playing => running;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Future<void> dispose() async {
    await positions.close();
    await super.dispose();
  }
}

const _lines = LyricsResult(hasSync: true, lines: [
  LyricLine(start: 0, end: 2, plainText: 'One'),
  LyricLine(start: 2, end: 4, plainText: 'Two'),
  LyricLine(start: 4, end: 9, plainText: 'Three'),
]);
const _words = LyricsResult(hasSync: true, bodyType: 'Syllable', lines: [
  LyricLine(start: 0, end: 5, lead: [
    LyricSyllable(text: 'Long', start: 0, end: 5),
  ]),
]);

var _frames = 0;
var _counting = false;

void main() {
  late _Clock clock;

  Future<void> show(WidgetTester tester, LyricsResult lyrics) async {
    SharedPreferences.setMockInitialValues({});
    await LyricsAppearance.instance.load();
    LyricsAppearance.instance.timingLeadMs = 0;
    addTearDown(() => LyricsAppearance.instance.timingLeadMs = 100);
    addTearDown(clock.dispose);
    await tester.pumpWidget(ShadcnApp(home: Scaffold(
        child: KaraokeLyrics(player: clock, lyrics: lyrics))));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Frames the lyrics ask for during [length], as the song moves with time.
  Future<int> frames(WidgetTester tester, Duration length) async {
    if (!_counting) {
      _counting = true;
      tester.binding.addPersistentFrameCallback((_) => _frames++);
    }
    final before = _frames;
    const step = Duration(milliseconds: 10);
    for (var at = Duration.zero; at < length; at += step) {
      if (clock.running) clock.time += step;
      await tester.pump(step);
    }
    return _frames - before;
  }

  setUp(() => clock = _Clock());

  testWidgets('untimed and paused lyrics draw nothing', (tester) async {
    clock.running = true;
    await show(tester, const LyricsResult(plain: 'Only words'));
    expect(await frames(tester, const Duration(seconds: 1)), 0);
    clock.running = false;
    for (final lyrics in [_lines, _words]) {
      await tester.pumpWidget(ShadcnApp(home: Scaffold(
          child: KaraokeLyrics(player: clock, lyrics: lyrics))));
      await frames(tester, const Duration(seconds: 2));
      expect(await frames(tester, const Duration(seconds: 1)), 0);
    }
  });

  testWidgets('line lyrics draw only around a line change', (tester) async {
    await show(tester, _lines);
    clock.running = true;
    await frames(tester, const Duration(milliseconds: 300));
    expect(await frames(tester, const Duration(milliseconds: 1300)), 0);
    // 1.6 s: crossing into the second line draws, and scrolls to it.
    final change = await frames(tester, const Duration(milliseconds: 800));
    expect(change, inInclusiveRange(1, 40));
  });

  testWidgets('word lyrics animate while playing and settle when paused',
      (tester) async {
    await show(tester, _words);
    clock.running = true;
    expect(await frames(tester, const Duration(seconds: 1)), greaterThan(40));
    clock.running = false;
    await frames(tester, const Duration(seconds: 3));
    expect(await frames(tester, const Duration(seconds: 1)), 0);
    // A seek while paused still moves the lyrics.
    clock.time = const Duration(seconds: 3);
    expect(await frames(tester, const Duration(seconds: 1)), greaterThan(0));
  });

  testWidgets('lyrics stop in the background and resume', (tester) async {
    await show(tester, _words);
    clock.running = true;
    void enter(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    enter(AppLifecycleState.inactive);
    enter(AppLifecycleState.hidden);
    await frames(tester, const Duration(milliseconds: 200));
    expect(await frames(tester, const Duration(seconds: 1)), 0);
    enter(AppLifecycleState.inactive);
    enter(AppLifecycleState.resumed);
    expect(await frames(tester, const Duration(seconds: 1)), greaterThan(40));
  });

  test('the lock screen hears about seeks, not every position', () async {
    SharedPreferences.setMockInitialValues({});
    final service = PlayerService(addonService: AddonService(), player: clock);
    addTearDown(service.dispose);
    clock.running = true;
    final handler = OrchidAudioHandler()..attach(service);
    await pumpEventQueue();
    var updates = 0;
    handler.playbackState.skip(1).listen((_) => updates++);
    for (var i = 0; i < 100; i++) {
      clock.positions.add(clock.time += const Duration(milliseconds: 1));
    }
    await pumpEventQueue();
    expect(updates, 0);
    clock.positions.add(clock.time = const Duration(seconds: 60));
    await pumpEventQueue();
    expect(updates, 1);
    expect(handler.playbackState.value.updatePosition,
        const Duration(seconds: 60));
    handler.detach();
  });

  testWidgets('a settled blur is baked, and drawn live again when it changes',
      (tester) async {
    Widget app(Color color) => material.Directionality(
        textDirection: TextDirection.ltr,
        child: BakedBlur(child: ColoredBox(color: color)));
    RenderBakedBlur blur() => tester.renderObject(find.byType(BakedBlur));
    await tester.pumpWidget(app(const Color(0xFFFF0000)));
    expect(blur().baked, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(blur().baked, isTrue);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(app(const Color(0xFF00FF00)));
    expect(blur().baked, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(blur().baked, isTrue);
    expect(tester.takeException(), isNull);
  });
}
