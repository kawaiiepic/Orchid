import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'grouped.dart';
import 'orchid_style.dart';

PageRoute<void> _orchidPageRoute(WidgetBuilder builder, RouteSettings settings) =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? CupertinoPageRoute<void>(builder: builder, settings: settings)
        : ShadcnPageRoute<void>(builder: builder, settings: settings);

const orchidMusicDetailRoute = 'orchid-music-detail';
const orchidAlbumRoute = 'orchid-album';

/// Shared content navigator keeps sidebar and mini-player outside page routes.
final orchidContentNavigatorKey = GlobalKey<NavigatorState>();

/// Music details, player, settings and feature views are real navigable
/// pages. Keep the old helper name for existing callers while transitioning
/// everything off modal sheets.
void showContentDrawer(
  BuildContext context, {
  required WidgetBuilder builder,
  double preferredWidth = 600,
  bool fullWidth = true,
  bool musicDetail = false,
  bool paper = false,
  // Pages that pad their own scroll view so content passes under the player.
  bool behindPlayer = false,
  // Full-bleed header with the back button floating over it at any width.
  bool immersive = false,
}) {
  final navigator =
      orchidContentNavigatorKey.currentState ?? Navigator.of(context);
  // The page opens inside the shell, which the expanded player covers.
  _closeFullScreenPlayer();
  navigator.push(_orchidPageRoute((pageContext) {
    final compact = MediaQuery.sizeOf(pageContext).width < 600;
    if (musicDetail && (compact || immersive)) {
      final page = Stack(children: [
          Positioned.fill(child: Builder(builder: builder)),
          Positioned(
            top: MediaQuery.paddingOf(pageContext).top + 6,
            left: 16,
            child: Semantics(
              label: 'Back',
              child: OrchidBackButton(onPressed: () => dismissContentDrawer(pageContext)),
            ),
          ),
        ]);
      if (!compact) return OrchidMusicSurface(child: page);
      return paper ? OrchidMusicSurface(child: page)
          : OrchidArtworkTheme(child: ColoredBox(color: OrchidStyle.ink, child: page));
    }
    return OrchidMusicSurface(child: SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(
            bottom: behindPlayer ? 0 : _detailBottomPadding(pageContext)),
        child: Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Semantics(
                label: 'Back',
                child: OrchidBackButton(onPressed: () => dismissContentDrawer(pageContext)),
              ),
            ),
          ),
          Expanded(child: Builder(builder: builder)),
        ]),
      ),
    ));
  }, RouteSettings(name: paper ? orchidAlbumRoute : musicDetail ? orchidMusicDetailRoute : null)));
}

double _detailBottomPadding(BuildContext context) {
  final dock = OrchidStyle.iosDockClearance(context);
  return dock == 0 ? 104 : dock + 16;
}

/// Close the current full page rather than dismissing a modal overlay.
void dismissContentDrawer(BuildContext context) {
  Navigator.of(context).maybePop();
}


Route<void>? _playerRoute;

void _closeFullScreenPlayer() {
  final route = _playerRoute;
  if (route == null || !route.isActive) return;
  if (route.isCurrent) {
    route.navigator?.pop();
  } else {
    // A song menu is still open above the player and dismisses itself.
    route.navigator?.removeRoute(route);
  }
}

/// The expanded music player is deliberately above the entire app shell.
void showFullScreenPlayer(BuildContext context, WidgetBuilder builder) {
  Widget player(BuildContext _) => OrchidArtworkTheme(child: Builder(builder: builder));
  final navigator = Navigator.of(context, rootNavigator: true);
  if (MediaQuery.sizeOf(context).shortestSide >= 600) {
    final route = ShadcnPageRoute<void>(builder: player);
    _playerRoute = route;
    navigator.push(route);
    return;
  }
  // Keep the previous route painted so the home screen is revealed as the
  // fullscreen player follows the finger.
  final route = PageRouteBuilder<void>(
    opaque: false,
    pageBuilder: (context, animation, secondaryAnimation) => player(context),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic))
          .animate(animation),
      child: child,
    ),
  );
  _playerRoute = route;
  navigator.push(route);
}

/// Native Liquid Glass mobile action drawer, using the package's modal
/// presentation, snap physics, drag handle and translucent surface.
void showOrchidActionDrawer(
  BuildContext context, {
  required Widget Function(BuildContext context, VoidCallback close) builder,
  double maxHeightFraction = .84,
}) {
  final fraction = maxHeightFraction.clamp(.2, .85);
  // Inside the player the sheet stays dark, elsewhere it follows the system.
  final theme = Theme.of(context);
  final light = OrchidStyle.isPaper(context);
  Widget themed(Widget child) => Theme(data: theme, child: DefaultTextStyle.merge(
    style: TextStyle(color: theme.colorScheme.foreground),
    child: IconTheme.merge(
      data: IconThemeData(color: theme.colorScheme.foreground), child: child)));
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 850 && OrchidStyle.iosDockClearance(context) == 0) {
    showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: const Color(0x00000000),
      transitionDuration: const Duration(milliseconds: 150),
      transitionBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (dialog, _, __) => Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 28, 106),
          child: SizedBox(
            width: 390,
            height: (size.height * fraction).clamp(0.0, size.height - 130),
            child: themed(MenuSurface(radius: 20, solid: true,
              child: Builder(builder: (context) =>
                builder(context, () => Navigator.of(dialog).pop())))),
          ),
        ),
      ),
    );
    return;
  }
  glass.GlassModalSheet.show<void>(
    context: context,
    useRootNavigator: true,
    halfSize: fraction,
    initialState: glass.GlassSheetState.half,
    // Expanded sheets switch from glass to an opaque fill. Keep that fill
    // paired with the theme the sheet was opened from.
    expandedColor: light ? const Color(0xFFF2F2F7) : OrchidStyle.panel,
    expandedDarkColor: light ? const Color(0xFFF2F2F7) : OrchidStyle.panel,
    dragIndicatorColor: Color(light ? 0x4D3C3C43 : 0x80FFFFFF),
    settings: glass.LiquidGlassSettings(
      glassColor: Color(light ? 0xE6F2F2F7 : 0xCF1D1D23), blur: 20, thickness: 18, lightIntensity: .3,
    ),
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * fraction,
      child: themed(Builder(
        builder: (context) => builder(
          context,
          () => Navigator.of(sheetContext, rootNavigator: true).pop(),
        ),
      )),
    ),
  );
}
