import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'orchid_style.dart';

/// A floating control over artwork. Keep the rim and the subtle reflection
/// visible even on platforms that fall back to a simple backdrop blur.
class PlayerGlass extends StatelessWidget {
  const PlayerGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.settings = const glass.LiquidGlassSettings(
      glassColor: Color(0x261C1627),
      blur: 12,
      thickness: 14,
      lightIntensity: .45,
      chromaticAberration: .008,
    ),
    this.quality = glass.GlassQuality.premium,
  });

  final Widget child;
  final double radius;
  final glass.LiquidGlassSettings settings;
  final glass.GlassQuality quality;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    if (MediaQuery.highContrastOf(context)) {
      final paper = settings == OrchidStyle.libraryGlassSettings;
      return ClipRRect(
        borderRadius: corners,
        child: ColoredBox(
          color: paper ? OrchidStyle.libraryPaper : OrchidStyle.panel,
          child: child,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: const [
          BoxShadow(
              color: Color(0x20000000), blurRadius: 12, offset: Offset(0, 5)),
        ],
      ),
      child: glass.GlassContainer(
        useOwnLayer: true,
        quality: quality,
        settings: settings,
        shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            border: Border.all(width: .8, color: const Color(0x42FFFFFF)),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x30FFFFFF), Color(0x12FFFFFF), Color(0x20FFFFFF)],
              stops: [0, .56, 1],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
