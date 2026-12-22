import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_style.dart';

/// Shared Orchid actions. Desktop uses clean, borderless translucent
/// controls, while mobile uses shader-backed liquid_glass_widgets.
abstract final class OrchidAdaptiveControls {
  static Widget input(
    BuildContext context, {
    required TextEditingController controller,
    required String placeholder,
    required ValueChanged<String> onSubmitted,
    bool enabled = true,
  }) {
    if (!OrchidStyle.isIOS) {
      return TextField(
          controller: controller,
          enabled: enabled,
          placeholder: Text(placeholder),
          onSubmitted: onSubmitted);
    }
    final colors = Theme.of(context).colorScheme;
    final text = DefaultTextStyle.of(context).style.copyWith(fontSize: 16);
    return OrchidGlassPanel(
        radius: 22,
        child: CupertinoTextField(
          controller: controller,
          enabled: enabled,
          placeholder: placeholder,
          onSubmitted: onSubmitted,
          decoration: null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          style: text.copyWith(color: colors.foreground),
          placeholderStyle: text.copyWith(color: colors.mutedForeground),
        ));
  }

  static Widget button({
    required VoidCallback? onPressed,
    required Widget child,
    bool prominent = false,
    bool useShadcn = false,
  }) {
    if (useShadcn && !OrchidStyle.isIOS) {
      return prominent
          ? PrimaryButton(onPressed: onPressed, child: child)
          : OutlineButton(onPressed: onPressed, child: child);
    }
    return Builder(builder: (context) {
      final liquid = OrchidStyle.liquid(context);
      if (OrchidStyle.isIOS && !liquid) {
        return prominent
            ? PrimaryButton(onPressed: onPressed, child: child)
            : OutlineButton(onPressed: onPressed, child: child);
      }
      if (liquid || (!prominent && MediaQuery.sizeOf(context).width < 850)) {
        final light = OrchidStyle.isPaper(context);
        final label = prominent
            ? OrchidStyle.musicText
            : light
                ? OrchidStyle.libraryLabel
                : OrchidStyle.musicText;
        return glass.GlassButton.custom(
          onTap: onPressed ?? () {},
          enabled: onPressed != null,
          useOwnLayer: true,
          settings: prominent
              ? OrchidStyle.actionGlass
              : light
                  ? OrchidStyle.libraryGlassSettings
                  : OrchidStyle.musicGlassSettings,
          quality:
              liquid ? glass.GlassQuality.premium : glass.GlassQuality.standard,
          style: prominent
              ? glass.GlassButtonStyle.prominent
              : glass.GlassButtonStyle.filled,
          shape: const glass.LiquidRoundedSuperellipse(borderRadius: 21),
          height: liquid ? 46 : 42,
          stretch: MediaQuery.disableAnimationsOf(context) ? 0 : 0.15,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: label,
                fontSize: 14,
                fontWeight: prominent ? FontWeight.w600 : FontWeight.w500,
              ),
              child: IconTheme.merge(
                  data: IconThemeData(color: label), child: child),
            ),
          ),
        );
      }
      final enabled = onPressed != null;
      final scheme = Theme.of(context).colorScheme;
      return MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: prominent ? scheme.primary : scheme.muted,
              borderRadius: BorderRadius.circular(22),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 14,
                height: 1.2,
                fontWeight: prominent ? FontWeight.w600 : FontWeight.w500,
                color: enabled
                    ? (prominent ? scheme.primaryForeground : scheme.foreground)
                    : const Color(0xFF9B8CAC),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconTheme.merge(
                      data: IconThemeData(
                          color: prominent
                              ? scheme.primaryForeground
                              : scheme.foreground),
                      child: child)
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
