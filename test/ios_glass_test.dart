import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:orchid/widgets/orchid_adaptive_controls.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

void main() {
  test('Glass controls keep flat edges in both themes and over artwork', () {
    for (final settings in [
      OrchidStyle.libraryGlassSettings,
      OrchidStyle.musicGlassSettings,
      OrchidStyle.actionGlass,
      OrchidStyle.artworkAction,
      OrchidStyle.glassSettings,
      OrchidStyle.desktopGlassSettings,
    ]) {
      expect(settings.shadowElevation, 0);
      expect(settings.rimShade, 0);
      expect(settings.rimLight, 0);
      expect(settings.lightIntensity, 0);
    }
  });

  testWidgets(
      'iOS keeps tinted actions interactive and offers a solid high contrast fallback',
      (tester) async {
    var taps = 0;
    Future<void> show(bool contrast) async {
      await tester.pumpWidget(ShadcnApp(
          home: MediaQuery(
              data: MediaQueryData(
                  size: const Size(390, 844), highContrast: contrast),
              child: Center(
                  child: OrchidGlassPanel(
                      child: OrchidAdaptiveControls.button(
                          prominent: true,
                          onPressed: () => taps++,
                          child: const Text('Play mix')))))));
      await tester.pumpAndSettle();
    }

    await show(false);
    expect(find.byType(glass.GlassContainer), findsWidgets);
    final action =
        tester.widget<glass.GlassButton>(find.byType(glass.GlassButton));
    expect(action.settings, OrchidStyle.actionGlass);
    expect(action.style, glass.GlassButtonStyle.filled);
    await tester.tap(find.text('Play mix'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    await show(true);
    expect(find.byType(glass.GlassContainer), findsNothing);
    expect(find.byType(glass.GlassButton), findsNothing);
    await tester.tap(find.text('Play mix'));
    await tester.pumpAndSettle();
    expect(taps, 2);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
