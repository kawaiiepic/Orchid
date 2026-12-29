import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/screens/full_player_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/content_drawer.dart';
import 'package:orchid/widgets/karaoke_lyrics.dart';
import 'package:orchid/widgets/queue_sheet.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('compact phones keep all three bottom actions in reach',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerService(addonService: AddonService());
    addTearDown(player.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(ShadcnApp(home: FullPlayerScreen(player: player)));
    await tester.pump();
    for (final label in ['Lyrics', 'Audio Output', 'Queue']) {
      final action = find.bySemanticsLabel(label);
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(action).dy, lessThanOrEqualTo(568));
      expect(tester.getSize(action).height, greaterThanOrEqualTo(44));
    }
    await tester.tap(find.bySemanticsLabel('Queue'));
    await tester.pump();
    expect(find.byType(MobilePlaybackQueue), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lyrics and queue switch inline without leaving the player',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerService(addonService: AddonService());
    addTearDown(player.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(ShadcnApp(home: FullPlayerScreen(player: player)));
    await tester.pump();
    final queue = find.bySemanticsLabel('Queue');
    final transport = find.bySemanticsLabel('Previous track');
    final transportCenter = tester.getCenter(transport);
    await tester.tap(queue);
    await tester.pump();
    expect(find.byType(MobilePlaybackQueue), findsOneWidget);
    expect(tester.getCenter(transport), transportCenter);
    expect(find.text('Queue is empty'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pump();
    expect(find.text('Recently Played'), findsOneWidget);
    final position = tester.getCenter(queue);
    await tester.tap(find.bySemanticsLabel('Lyrics'));
    await tester.pump();
    expect(find.byType(MobilePlaybackQueue), findsNothing);
    expect(find.byType(KaraokeLyrics), findsOneWidget);
    expect(tester.getCenter(queue), position);
    expect(tester.getCenter(transport), transportCenter);
    await tester.tap(find.bySemanticsLabel('Lyrics'));
    await tester.pump();
    expect(find.byKey(const ValueKey('mobile-cover')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'desktop player minimizes by button and Escape; portrait uses the artwork layout',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerService(addonService: AddonService());
    addTearDown(player.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 720);
    await tester.pumpWidget(ShadcnApp(home: Builder(builder: (context) {
      return Scaffold(
          child: PrimaryButton(
        child: const Text('Open player'),
        onPressed: () => showFullScreenPlayer(
            context, (_) => FullPlayerScreen(player: player)),
      ));
    })));
    Future<void> open() async {
      await tester.tap(find.text('Open player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FullPlayerScreen), findsOneWidget);
    }

    player.error = 'Test source denied the stream request (HTTP 403).';
    await open();
    expect(find.textContaining('HTTP 403'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Minimize player'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);

    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 59);
    tester.view.viewPadding = const FakeViewPadding(top: 59);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    await open();
    final handle = find.bySemanticsLabel('Minimize player');
    final bar = find.descendant(of: handle, matching: find.byType(Container));
    expect(tester.getCenter(bar).dy, inInclusiveRange(59, 73));
    expect(tester.getSize(handle).height, greaterThanOrEqualTo(44));
    final cover = find.byKey(const ValueKey('mobile-cover'));
    final size = tester.getSize(cover);
    // The cover runs edge to edge, from the top of the screen.
    expect(size.width, 390);
    expect(tester.getTopLeft(cover), Offset.zero);
    Element art() => tester.element(
        find.descendant(of: cover, matching: find.byType(ClipRect)).first);
    final loaded = art();
    // Tapping the cover hides the controls.
    await tester.tapAt(tester.getCenter(cover));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('clean-player')), findsOneWidget);
    // Its video keeps playing: the cover is never rebuilt from scratch.
    expect(art(), same(loaded));
    await tester.tapAt(const Offset(190, 180));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(art(), same(loaded));
    await tester.tap(find.bySemanticsLabel('Minimize player'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
