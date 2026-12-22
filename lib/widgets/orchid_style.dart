import 'dart:ui' show ImageFilter;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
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
      icon: Icon(LucideIcons.chevronLeft,
        size: 23, color: Theme.of(context).colorScheme.foreground),
      onTap: onPressed,
      width: 48,
      height: 48,
      useOwnLayer: true,
      quality: glass.GlassQuality.premium,
      settings: OrchidStyle.isPaper(context)
        ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
      shape: const glass.LiquidOval(),
      style: glass.GlassButtonStyle.filled,
      stretch: 0.1,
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

  // A single orchid accent across account, navigation and playback.
  static const violet = Color(0xFFB598FF);
  static const lilac = Color(0xFFDAC9FF);
  static const pink = Color(0xFFF1A5DF);
  static const ink = Color(0xFF101013);
  static const panel = Color(0xFF1D1C21);
  static const panelLight = Color(0xFF29282F);

  static final colorScheme = ColorSchemes.darkGray.blue.copyWith(
    background: () => ink,
    foreground: () => musicText,
    primary: () => violet,
    primaryForeground: () => const Color(0xFF211337),
    mutedForeground: () => musicSecondary,
    muted: () => panelLight,
    ring: () => violet,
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
  static const libraryAccent = Color(0xFF7734CC);
  static bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool liquid(BuildContext context) =>
      isIOS && !MediaQuery.highContrastOf(context);

  // Prominent buttons amplify this tint in the glass shader.
  static const actionGlass = glass.LiquidGlassSettings(
    glassColor: Color(0x606426BD), blur: 12, thickness: 13,
    lightIntensity: .32, chromaticAberration: .008,
  );

  static const libraryGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0xA8F7F7F9),
    blur: 14,
    thickness: 18,
    chromaticAberration: 0.008,
    lightIntensity: 0.4,
  );

  static const musicText = Color(0xFFFAFAFC);
  static const musicSecondary = Color(0xFFB4B4BD);
  static const musicAccent = Color(0xFFC4A5FF);
  static const musicDivider = Color(0x24FFFFFF);

  static const musicGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x692D2D34),
    blur: 14,
    thickness: 18,
    chromaticAberration: 0.008,
    lightIntensity: 0.35,
  );

  /// Shared neutral glass material for Orchid's floating chrome.
  static const glassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x5529282F),
    blur: 12,
    thickness: 24,
    chromaticAberration: 0.012,
    // Keep refraction and tint, but remove the bright specular perimeter.
    lightIntensity: 0,
    ambientStrength: 0,
    ambientRim: 0,
    fresnelStrength: 0,
    glowIntensity: 0,
    rimLight: 0,
    rimShade: 0,
    shadowElevation: 0,
  );

  /// Reduced-distortion material for Linux/Windows glass chrome.
  /// Keep the background frosted while minimizing pixelated refraction.
  static const desktopGlassSettings = glass.LiquidGlassSettings(
    glassColor: Color(0x8429282F),
    blur: 7,
    thickness: 9,
    refractiveIndex: 1.015,
    chromaticAberration: 0,
    saturation: 1,
    lightIntensity: 0,
    ambientStrength: 0,
    ambientRim: 0,
    fresnelStrength: 0,
    glowIntensity: 0,
    rimLight: 0,
    rimShade: 0,
    shadowElevation: 0,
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
          colors: [Color(0xFF432965), panelLight, panel],
        ),
        border: Border.all(color: violet.withValues(alpha: 0.26)),
      );
}

/// Browsing surfaces inherit the current system theme, including nested routes.
class OrchidMusicSurface extends StatelessWidget {
  const OrchidMusicSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Give the floating controls a softly tinted backdrop even on empty pages.
    return DecoratedBox(
      decoration:BoxDecoration(
        color:scheme.background,
        gradient:OrchidStyle.liquid(context) ? RadialGradient(
          center:const Alignment(.7,-1),radius:1.12,
          colors:[Color.alphaBlend(scheme.primary.withValues(alpha:.115),scheme.background),
            scheme.background],
        ):null,
      ),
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

class OrchidSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final double? titleSize;
  const OrchidSectionHeader({
    super.key, required this.title, this.subtitle, this.trailing, this.titleSize,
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
            Text(title, style: TextStyle(
              fontSize: titleSize ?? (compact ? 24 : 25),
              letterSpacing: -.55,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.foreground,
            )),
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

class OrchidHero extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;
  final Widget? action;
  final String? imageUrl;

  const OrchidHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    this.action,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 850;
    return Padding(
    padding: EdgeInsets.fromLTRB(0, 8, 0, compact ? 18 : 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(
          color: Theme.of(context).colorScheme.foreground,
          letterSpacing: -1.1,
          fontSize: compact ? 36 : 38,
          fontWeight: FontWeight.w700,
        )),
        const SizedBox(height: 7),
        Text(description, style: TextStyle(
          color: Theme.of(context).colorScheme.mutedForeground,
          fontSize: 16,
        )),
        if (action != null) ...[
          const SizedBox(height: 12),
          action!,
        ],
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
    if (OrchidStyle.isPaper(context)) {
      return Container(
        decoration: BoxDecoration(color: OrchidStyle.inset,
          borderRadius: BorderRadius.circular(radius)),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    if (desktop && desktopLiquidGlass) {
      // Keep controls above a low-distortion shader backdrop. Cropping the
      // oversized shape removes the bright outline without suppressing blur.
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
                  settings: OrchidStyle.desktopGlassSettings,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            child,
          ],
        ),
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
