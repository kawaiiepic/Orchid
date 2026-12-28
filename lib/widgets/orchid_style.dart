import 'dart:ui' show ImageFilter;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator, CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:sizer/sizer.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class OrchidLoadingIndicator extends StatelessWidget {
  const OrchidLoadingIndicator({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: CupertinoActivityIndicator(radius: 9,
      color: color ?? Theme.of(context).colorScheme.foreground),
  );
}

/// Compact iOS-style glass navigation button with a true circular shape.
class OrchidBackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const OrchidBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: glass.GlassButton(
      icon: Icon(CupertinoIcons.chevron_back,
        size: 24, color: Theme.of(context).colorScheme.foreground),
      onTap: onPressed,
      width: 48,
      height: 48,
      useOwnLayer: true,
      quality: glass.GlassQuality.premium,
      settings: OrchidStyle.isPaper(context)
        ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
      shape: const glass.LiquidOval(),
      style: glass.GlassButtonStyle.filled,
      stretch: MediaQuery.disableAnimationsOf(context)?0:0.1,
    ),
  );
}

/// Shared visual language for Orchid's browsing surfaces.
abstract final class OrchidStyle {
  // Keep desktop's original metrics; use Sizer's viewport width to make
  // phone layouts denser without scaling tap targets to unusable sizes.
  static double compact(BuildContext context, double value) {
    if (MediaQuery.sizeOf(context).width >= 600) return value;
    final factor = (Adaptive.w(100) / 450).clamp(0.76, 0.88);
    return value * factor;
  }

  // The compact floating dock overlays the scrollable content on every
  // platform. Leave enough trailing scroll extent to pull the final card
  // fully above the dock while drawing the page behind the system safe area.
  static double iosDockClearance(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 850 &&
        (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android))) {
      return 0;
    }
    return 124 + MediaQuery.viewPaddingOf(context).bottom;
  }

  // Desktop playback bar is 82 points tall and floats 16 above the edge.
  static double playerClearance(BuildContext context) {
    final dock = iosDockClearance(context);
    return dock == 0 ? 98 : dock;
  }

  // System blue across navigation, links and selection. Red is kept for
  // Favorite Songs and for actions that clear or remove something.
  static const accent = Color(0xFF0A84FF);
  static const accentSoft = accent;
  static const star = Color(0xFFFFCC00);
  static const favorite = Color(0xFFFA2D48);
  static const pink = Color(0xFFF1A5DF);
  static const ink = Color(0xFF161617);
  static const panel = Color(0xFF232325);
  static const panelLight = Color(0xFF303033);

  static bool get isPhonePlatform => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Phones use true black; desktop windows use the lighter window grey.
  static Color get darkSurface =>
      isPhonePlatform ? const Color(0xFF000000) : const Color(0xFF1E1E20);

  /// The platform's system font, falling back to the bundled Geist.
  static Typography get typography => const Typography.geist().copyWith(
        sans: () => TextStyle(
          fontFamily: kIsWeb
              ? null
              : switch (defaultTargetPlatform) {
                  TargetPlatform.iOS => 'CupertinoSystemText',
                  TargetPlatform.macOS => '.AppleSystemUIFont',
                  _ => 'SF Pro',
                },
          fontFamilyFallback: const [
            'SF Pro', 'SF Pro Text', 'Inter', 'packages/shadcn_flutter/GeistSans',
          ],
        ),
      );

  /// Play and other primary actions are a plain ink pill, white on dark.
  static Color pill(BuildContext context) =>
      isPaper(context) ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  static Color onPill(BuildContext context) =>
      isPaper(context) ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  static glass.LiquidGlassSettings actionGlassFor(BuildContext context) =>
      isPaper(context) ? actionGlass : artworkAction;
  static Color destructive(BuildContext context) => isPaper(context)
      ? const Color(0xFFFF3B30) : const Color(0xFFFF453A);

  static ColorScheme get colorScheme => ColorSchemes.darkGray.blue.copyWith(
    background: () => darkSurface,
    foreground: () => musicText,
    primary: () => accent,
    primaryForeground: () => const Color(0xFFFFFFFF),
    mutedForeground: () => musicSecondary,
    muted: () => panelLight,
    ring: () => accent,
    card: () => panel,
    popover: () => panelLight,
  );

  // Light library and artwork-backed music surfaces share the same geometry.
  static bool isPaper(BuildContext context) =>
      Theme.of(context).colorScheme.brightness == Brightness.light;
  static SystemUiOverlayStyle systemBars(BuildContext context) =>
      (isPaper(context) ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
          .copyWith(
            statusBarColor: const Color(0x00000000),
            systemNavigationBarColor: Theme.of(context).colorScheme.background,
          );

  static const libraryPaper = Color(0xFFFFFFFF);
  static const inset = Color(0xFFF2F2F6);
  static const separator = Color(0x30000000);
  static const heading = TextStyle(fontSize: 37, fontWeight: FontWeight.w700,
    letterSpacing: -1.1, height: 1.12);
  static final paperScheme = ColorSchemes.lightNeutral.copyWith(
    background: () => libraryPaper, foreground: () => libraryLabel,
    primary: () => libraryAccent, primaryForeground: () => libraryPaper,
    muted: () => inset, mutedForeground: () => librarySecondary,
    card: () => inset, ring: () => libraryAccent,
  );
  static const libraryLabel = Color(0xFF111114);
  static const librarySecondary = Color(0xFF64646C);
  static const libraryAccent = Color(0xFF007AFF);
  static bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool liquid(BuildContext context) =>
      isIOS && !MediaQuery.highContrastOf(context);

  // A flat tint supplies contrast without a shadow or a simulated bevel.
  static const actionGlass = glass.LiquidGlassSettings(
    glassColor: Color(0xF5000000), blur: 12, thickness: 4,
    lightIntensity: 0, ambientStrength: 0, ambientRim: 0, fresnelStrength: 0,
    glowIntensity: 0, rimLight: 0, rimShade: 0, shadowElevation: 0,
    chromaticAberration: 0, refractiveIndex: 1.01,
  );

  static final artworkAction = actionGlass.copyWith(
    glassColor: const Color(0xF5FFFFFF),
  );

  static const libraryGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x9EF9F9FB), blur: 10, thickness: 18,
    refractiveIndex: 1.12, saturation: 1.35, chromaticAberration: .006,
    lightIntensity: .55, ambientStrength: .08, fresnelStrength: .6,
    glowIntensity: .35, shadowElevation: .6,
  );

  static const musicText = Color(0xFFFAFAFC);
  static const musicSecondary = Color(0xFFB4B4BD);
  static const musicAccent = accent;
  static const musicDivider = Color(0x24FFFFFF);

  static const musicGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x6E2A2A2D), blur: 10, thickness: 18,
    refractiveIndex: 1.12, saturation: 1.35, chromaticAberration: .006,
    lightIntensity: .5, ambientStrength: .08, fresnelStrength: .55,
    glowIntensity: .35, shadowElevation: .5,
  );

  /// Shared neutral glass material for Orchid's floating chrome.
  static const glassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x33303033), blur: 9, thickness: 22,
    refractiveIndex: 1.15, saturation: 1.3, chromaticAberration: .01,
    lightIntensity: .5, ambientStrength: .08, fresnelStrength: .55,
    glowIntensity: .35, shadowElevation: 0,
  );

  /// Reduced-distortion material for Linux/Windows glass chrome.
  /// Keep the background frosted while minimizing pixelated refraction.
  static const desktopGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x8C2A2A2D), blur: 12, thickness: 16,
    refractiveIndex: 1.1, saturation: 1.3, chromaticAberration: 0,
    lightIntensity: .42, ambientStrength: .08, fresnelStrength: .45,
    glowIntensity: .35, shadowElevation: .5,
  );

  static BoxDecoration panelDecoration(BuildContext context, {double radius = 22}) =>
      BoxDecoration(
        color: Theme.of(context).colorScheme.card,
        borderRadius: BorderRadius.circular(radius),
      );

  static BoxDecoration gradientDecoration({double radius = 24}) =>
      BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F3A5A), panelLight, panel],
        ),
        border: Border.all(color: accent.withValues(alpha: 0.26)),
      );
}

/// Browsing surfaces inherit the current system theme, including nested routes.
class OrchidMusicSurface extends StatelessWidget {
  const OrchidMusicSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.background,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: scheme.foreground, fontSize: 16),
        child: IconTheme.merge(
          data: IconThemeData(color: OrchidStyle.isPaper(context)
              ? OrchidStyle.libraryAccent : OrchidStyle.musicAccent),
          child: child,
        ),
      ),
    );
  }
}

/// Artwork and dark glass keep light controls even in system light mode.
class OrchidArtworkTheme extends StatelessWidget {
  const OrchidArtworkTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(colorScheme: () => OrchidStyle.colorScheme),
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: OrchidStyle.colorScheme.foreground),
        child: IconTheme.merge(
          data: IconThemeData(color: OrchidStyle.colorScheme.foreground),
          child: child,
        ),
      ),
    ),
  );
}

/// Dialogs sit outside any page, so they set their own text and icon colours.
class OrchidDialogText extends StatelessWidget {
  const OrchidDialogText({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.foreground;
    return DefaultTextStyle.merge(style: TextStyle(color: color),
      child: IconTheme.merge(data: IconThemeData(color: color), child: child));
  }
}

class OrchidSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final double? titleSize;

  /// Opens the full list; shows a chevron beside the title when set.
  final VoidCallback? onOpen;
  const OrchidSectionHeader({
    super.key, required this.title, this.subtitle, this.trailing, this.titleSize,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 850;
    return Padding(
    padding: EdgeInsets.only(bottom: compact ? 11 : 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: onOpen != null,
              child: MouseRegion(
                cursor: onOpen == null
                    ? MouseCursor.defer : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(title, style: TextStyle(
                      fontSize: titleSize ?? (compact ? 24 : 19),
                      letterSpacing: compact ? -.45 : -.3,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.foreground,
                    ))),
                    if (onOpen != null) Padding(
                      padding: const EdgeInsets.only(left: 5, top: 2),
                      child: Icon(CupertinoIcons.chevron_forward,
                        size: compact ? 18 : 15,
                        color: Theme.of(context).colorScheme.mutedForeground)),
                  ]),
                ),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(subtitle!).small().muted(),
            ],
          ],
        )),
        if (trailing != null) trailing!,
      ],
    ),
    );
  }
}

/// Shared Orchid glass surface using liquid_glass_widgets on every platform.
/// Desktop content can still opt out of an individual panel background.
class OrchidGlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;
  final bool transparentOnDesktop;
  final bool desktopLiquidGlass;

  const OrchidGlassPanel({
    super.key,
    required this.child,
    this.radius = 16,
    this.blur = 16,
    this.transparentOnDesktop = true,
    this.desktopLiquidGlass = false,
  });

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 850;
    if (OrchidStyle.isIOS) {
      if (!OrchidStyle.liquid(context)) {
        return ClipRRect(borderRadius:BorderRadius.circular(radius),
          child:ColoredBox(color:Theme.of(context).colorScheme.card,child:child));
      }
      // Keep the refracted edge visible on both light and dark artwork.
      return glass.GlassContainer(
        useOwnLayer:true,
        quality:glass.GlassQuality.standard,
        clipBehavior:Clip.antiAlias,
        shape:glass.LiquidRoundedSuperellipse(borderRadius:radius),
        settings:OrchidStyle.isPaper(context)
            ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
        child:child,
      );
    }
    if (transparentOnDesktop && desktop) return child;
    if (desktop && desktopLiquidGlass && !MediaQuery.highContrastOf(context)) {
      return glass.GlassContainer(
        useOwnLayer: true,
        quality: glass.GlassQuality.standard,
        clipBehavior: Clip.antiAlias,
        shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
        settings: OrchidStyle.isPaper(context)
            ? OrchidStyle.libraryGlassSettings
            : OrchidStyle.desktopGlassSettings,
        child: child,
      );
    }
    if (OrchidStyle.isPaper(context)) {
      return Container(
        decoration: BoxDecoration(color: OrchidStyle.inset,
          borderRadius: BorderRadius.circular(radius)),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    if (desktop) {
      // Blur only the backdrop, not this panel's text or controls.
      // A clipped Flutter BackdropFilter avoids the low-resolution
      // refraction artifacts from the Linux glass shader.
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: ColoredBox(
            color: const Color(0xED242329),
            child: child,
          ),
        ),
      );
    }
    // The shader draws its specular edge even with rim/light settings at
    // zero. Oversize the glass backdrop and crop the perimeter away, leaving
    // only the tinted, refracted center visible.
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          Positioned.fill(
            left: -8, top: -8, right: -8, bottom: -8,
            child: IgnorePointer(
              child: glass.GlassContainer(
                useOwnLayer: true,
                quality: glass.GlassQuality.standard,
                shape: glass.LiquidRoundedSuperellipse(
                  borderRadius: radius + 8),
                settings: OrchidStyle.glassSettings,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
