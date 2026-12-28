import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'orchid_style.dart';

/// Lit translucent controls with a fine edge for contrast over any content.
class PlayerGlass extends StatelessWidget {
  const PlayerGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.settings = OrchidStyle.glassSettings,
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
    final light = settings == OrchidStyle.libraryGlassSettings;
    return glass.GlassContainer(
      useOwnLayer: true,
      quality: quality,
      settings: settings,
      shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x1FFFFFFF),
          borderRadius: corners,
          border: Border.all(
              width: .7,
              color:
                  light ? const Color(0x1F000000) : const Color(0x30FFFFFF)),
        ),
        child: child,
      ),
    );
  }
}
