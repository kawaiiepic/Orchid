import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/widgets/content_drawer.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('a page opened from the full-screen player is visible at $size',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(OrchidApp(
          home: Navigator(
              key: orchidContentNavigatorKey,
              onGenerateRoute: (_) => ShadcnPageRoute<void>(
                  builder: (context) => GhostButton(
                      onPressed: () => showFullScreenPlayer(
                          context,
                          (player) => GhostButton(
                              onPressed: () => showContentDrawer(player,
                                  musicDetail: true,
                                  builder: (_) => const Text('Artist page')),
                              child: const Text('Go to Artist'))),
                      child: const Text('Open player'))))));
      await t.tap(find.text('Open player'));
      await t.pumpAndSettle();
      await t.tap(find.text('Go to Artist'));
      await t.pumpAndSettle();
      expect(find.text('Go to Artist'), findsNothing);
      expect(find.text('Artist page').hitTestable(), findsOneWidget);
    });
  }
}
