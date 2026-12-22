import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'browse_spotlight.dart';
import 'orchid_adaptive_controls.dart';
import 'orchid_style.dart';

/// Rounded sleeve and a fine edge keep both very dark and white covers
/// visible against the surrounding album wash.
class CatalogSleeve extends StatelessWidget {
  const CatalogSleeve(
      {super.key,
      required this.child,
      this.radius = 16,
      this.elevated = false});
  final Widget child;
  final double radius;
  final bool elevated;
  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    final light = OrchidStyle.isPaper(context);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: corners, boxShadow: [
        BoxShadow(
            color: const Color(0xff000000).withValues(alpha: light ? .13 : .25),
            blurRadius: elevated ? 24 : 9,
            spreadRadius: elevated ? -4 : -3,
            offset: Offset(0, elevated ? 11 : 4)),
      ]),
      child: ClipRRect(
          borderRadius: corners,
          child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(
                      color: light
                          ? const Color(0x16000000)
                          : const Color(0x28ffffff),
                      width: .7)),
              child: child)),
    );
  }
}

class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState(
      {super.key,
      required this.title,
      required this.hint,
      this.icon = CupertinoIcons.music_note_2,
      this.action,
      this.onTap});
  final String title;
  final String hint;
  final IconData icon;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ExcludeSemantics(
                      child: SizedBox(
                          width: 112,
                          height: 86,
                          child: Stack(alignment: Alignment.center, children: [
                            for (final side in [-1, 1])
                              Transform.translate(
                                  offset: Offset(17.0 * side, 2),
                                  child: Transform.rotate(
                                      angle: .22 * side,
                                      child: Container(
                                          width: 62,
                                          height: 62,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(15),
                                              gradient: LinearGradient(
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                  colors: side == -1
                                                      ? const [
                                                          Color(0xfff7c3e5),
                                                          Color(0xffdf5c87)
                                                        ]
                                                      : const [
                                                          Color(0xffb598ff),
                                                          Color(0xff5139c1)
                                                        ]))))),
                            BrowseGlass(
                                radius: 18,
                                child: SizedBox.square(
                                    dimension: 68,
                                    child: Icon(icon,
                                        size: 31, color: colors.foreground))),
                          ]))),
                  const SizedBox(height: 12),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 21,
                          letterSpacing: -.45,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 15,
                          height: 1.35,
                          color: colors.mutedForeground)),
                  if (action != null && onTap != null) ...[
                    const SizedBox(height: 16),
                    OrchidAdaptiveControls.button(
                        onPressed: onTap,
                        prominent: true,
                        child: Text(action!)),
                  ],
                ]))));
  }
}
