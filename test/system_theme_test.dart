import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

void main() {
  for (final initial in Brightness.values) {
    testWidgets('starts in $initial and follows appearance changes',
        (tester) async {
      final device = tester.platformDispatcher;
      addTearDown(device.clearPlatformBrightnessTestValue);
      device.platformBrightnessTestValue = initial;
      await tester.pumpWidget(const OrchidApp(
        home: OrchidMusicSurface(
          child: Column(children: [
            Text('Library', style: OrchidStyle.heading),
            OrchidArtworkTheme(child: Text('Player')),
          ]),
        ),
      ));
      await tester.pumpAndSettle();

      void check(Brightness brightness) {
        final context = tester.element(find.text('Library'));
        final scheme = Theme.of(context).colorScheme;
        expect(scheme.brightness, brightness);
        expect(
            scheme.background,
            brightness == Brightness.light
                ? OrchidStyle.libraryPaper
                : OrchidStyle.darkSurface);
        expect(DefaultTextStyle.of(context).style.color, scheme.foreground);
        expect(OrchidStyle.systemBars(context).statusBarBrightness, brightness);
        final player = tester.element(find.text('Player'));
        expect(Theme.of(player).colorScheme.brightness, Brightness.dark);
      }

      check(initial);
      final next =
          initial == Brightness.light ? Brightness.dark : Brightness.light;
      device.platformBrightnessTestValue = next;
      await tester.pumpAndSettle();
      check(next);
    });
  }
}
