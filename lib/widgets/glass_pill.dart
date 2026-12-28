import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'orchid_style.dart';

/// Toolbar buttons sharing one glass capsule.
class GlassPill extends StatelessWidget {
  const GlassPill({super.key, required this.children, this.height = 44});
  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) {
    final row = SizedBox(
        height: height,
        child: Row(mainAxisSize: MainAxisSize.min, children: children));
    if (!OrchidStyle.liquid(context)) {
      return DecoratedBox(
          decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.muted,
              borderRadius: BorderRadius.circular(height / 2)),
          child: row);
    }
    return glass.GlassContainer(
        useOwnLayer: true,
        quality: glass.GlassQuality.premium,
        clipBehavior: Clip.antiAlias,
        settings: OrchidStyle.isPaper(context)
            ? OrchidStyle.libraryGlassSettings
            : OrchidStyle.musicGlassSettings,
        shape: glass.LiquidRoundedSuperellipse(borderRadius: height / 2),
        child: row);
  }
}

/// One icon inside a [GlassPill]. Leave [onTap] null when a menu wraps it.
class GlassPillButton extends StatelessWidget {
  const GlassPillButton(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
              width: 46,
              height: 44,
              child: Icon(icon,
                  size: 21,
                  color: Theme.of(context).colorScheme.foreground))));
}
