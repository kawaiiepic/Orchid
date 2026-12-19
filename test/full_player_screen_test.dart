import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/screens/full_player_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/content_drawer.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
    await tester.tap(find.text('Minimize'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);

    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 59);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    await open();
    final handle = find.bySemanticsLabel('Minimize player');
    final bar = find.descendant(of: handle, matching: find.byType(Container));
    expect(tester.getCenter(bar).dy, inInclusiveRange(59, 73));
    expect(tester.getSize(handle).height, greaterThanOrEqualTo(44));
    expect(find.byType(ShaderMask), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Minimize player'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayerScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
