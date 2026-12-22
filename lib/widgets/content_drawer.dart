import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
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
}) {
  (orchidContentNavigatorKey.currentState ?? Navigator.of(context))
      .push(_orchidPageRoute((pageContext) {
    if (musicDetail && MediaQuery.sizeOf(pageContext).width < 600) {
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
      return paper ? OrchidMusicSurface(child: page)
          : OrchidArtworkTheme(child: ColoredBox(color: OrchidStyle.ink, child: page));
    }
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: _detailBottomPadding(pageContext)),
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
    );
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


/// The expanded music player is deliberately above the entire app shell.
void showFullScreenPlayer(BuildContext context, WidgetBuilder builder) {
  Widget player(BuildContext _) => OrchidArtworkTheme(child: Builder(builder: builder));
  final navigator = Navigator.of(context, rootNavigator: true);
  if (MediaQuery.sizeOf(context).shortestSide >= 600) {
    navigator.push(ShadcnPageRoute<void>(builder: player));
    return;
  }
  // Keep the previous route painted so the home screen is revealed as the
  // fullscreen player follows the finger.
  navigator.push(PageRouteBuilder<void>(
    opaque: false,
    pageBuilder: (context, animation, secondaryAnimation) => player(context),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic))
          .animate(animation),
      child: child,
    ),
  ));
}

/// Native Liquid Glass mobile action drawer, using the package's modal
/// presentation, snap physics, drag handle and translucent surface.
void showOrchidActionDrawer(
  BuildContext context, {
  required Widget Function(BuildContext context, VoidCallback close) builder,
  double maxHeightFraction = .84,
}) {
  final fraction = maxHeightFraction.clamp(.2, .85);
  glass.GlassModalSheet.show<void>(
    context: context,
    useRootNavigator: true,
    halfSize: fraction,
    initialState: glass.GlassSheetState.half,
    // Expanded sheets switch from glass to an opaque fill. Keep that fill
    // paired with the artwork theme even in a light system appearance.
    expandedColor: OrchidStyle.panel,
    expandedDarkColor: OrchidStyle.panel,
    dragIndicatorColor: const Color(0x80FFFFFF),
    settings: const glass.LiquidGlassSettings(
      glassColor: Color(0xCF1D1D23), blur: 20, thickness: 18, lightIntensity: .3,
    ),
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * fraction,
      child: OrchidArtworkTheme(child: Builder(
        builder: (context) => builder(
          context,
          () => Navigator.of(sheetContext, rootNavigator: true).pop(),
        ),
      )),
    ),
  );
}
