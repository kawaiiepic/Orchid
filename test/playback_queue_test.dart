import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/playback_failure.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/queue_sheet.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

TrackResult song(String id) => TrackResult(
      id: id,
      title: id,
      artist: 'Artist',
      sourceName: 'Test',
      sourceId: 'test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final a = song('A'), b = song('B'), c = song('C'), d = song('D');

  PlayerService makePlayer() {
    SharedPreferences.setMockInitialValues({'orchid_keep_playing': false});
    final player = PlayerService(addonService: AddonService())
      ..queue = [a, b, c, d]
      ..current = b
      ..queueIndex = 1
      ..history = [a];
    addTearDown(player.dispose);
    return player;
  }

  test('edits preserve history, playing song, and duplicate entries', () {
    final player = makePlayer();
    player.moveUpcoming(3, 2);
    expect(player.queue, [a, b, d, c]);
    player.moveUpcoming(2, 3);
    player.addNextToQueue(d);
    player.removeUpcoming(4);
    expect(player.queue, [a, b, d, c]);
    player.moveUpcoming(2, 1);
    player.removeUpcoming(1);
    player.removeUpcoming(99);
    expect(player.queue, [a, b, d, c]);
    player.clearUpcoming();
    expect(player.queue, [a, b]);
    expect(player.history, [a]);
    expect(player.current, b);
    expect(player.queueIndex, 1);
    expect(player.hasQueuedNext, isFalse);
  });

  test('selecting a later duplicate preserves its exact queue position',
      () async {
    final player = makePlayer()..queue = [a, b, c, a, d];
    // No providers are installed, so resolution ends locally after selection.
    await expectLater(
        player.playQueueIndex(3), throwsA(isA<PlaybackFailure>()));
    expect(player.queueIndex, 3);
    expect(player.current, a);
    expect(player.queue, [a, b, c, a, d]);
  });

  test('repeat all wraps to the first song even without autoplay', () async {
    final player = makePlayer()
      ..queue = [a, b]
      ..repeatMode = OrchidRepeatMode.all
      ..keepPlaying = false;
    await expectLater(player.playNext(), throwsA(isA<PlaybackFailure>()));
    expect(player.queueIndex, 0);
    expect(player.current, a);
    expect(player.history.last, b);
  });

  testWidgets('desktop queue lists upcoming tracks before history',
      (tester) async {
    final player = makePlayer()..resolving = true;
    await tester.pumpWidget(ShadcnApp(
        home: Builder(
            builder: (context) => Scaffold(
                child: PrimaryButton(
                    onPressed: () => showQueueSheet(context, player),
                    child: const Text('Open queue'))))));
    await tester.tap(find.text('Open queue'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('C')).dy,
        lessThan(tester.getTopLeft(find.text('A')).dy));
    await tester.tap(find.bySemanticsLabel('Remove C from queue'));
    await tester.pump();
    expect(player.queue, [a, b, d]);
  });

  testWidgets(
      'narrow mobile queue supports dragging, removing and confirming clear',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final player = makePlayer()..resolving = true;
    await tester.pumpWidget(
        ShadcnApp(home: Scaffold(child: MobilePlaybackQueue(player: player))));
    await tester.pump();
    final drag = await tester.startGesture(
        tester.getCenter(find.byIcon(CupertinoIcons.line_horizontal_3).first));
    await tester.pump();
    for (var step = 0; step < 12; ++step) {
      await drag.moveBy(const Offset(0, 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(player.queue, [a, b, d, c]);
    await tester.tap(find.bySemanticsLabel('Remove C from queue'));
    await tester.pump();
    expect(player.queue, [a, b, d]);
    expect(find.text('C'), findsNothing);
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(player.queue, [a, b, d]);
    await tester.tap(find.text('Clear all'));
    await tester.pump();
    expect(player.queue, [a, b]);
    expect(find.text('Queue is empty'), findsOneWidget);
  });
}
