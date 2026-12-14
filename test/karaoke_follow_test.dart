import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/widgets/karaoke_lyrics.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ClockPlayer extends OrchidAudioPlayer {
  Duration time = Duration.zero;

  @override
  Duration get position => time;
}

void main() {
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
    final viewport = find.byType(ScrollablePositionedList);
    expect(find.text('Lyric number 100'), findsNothing);
    player.time = const Duration(seconds: 201);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final line = find.text('Lyric number 100');
    expect(line, findsOneWidget);
    expect(tester.getRect(viewport).contains(tester.getCenter(line)), isTrue);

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
