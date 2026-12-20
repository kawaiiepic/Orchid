import 'package:flutter/widgets.dart';

/// Sections live inside an IndexedStack, not on separate Navigator routes.
/// Only the visible section should handle a system back or edge swipe.
class MobileSectionNavigation extends StatefulWidget {
  const MobileSectionNavigation(
      {super.key,
      required this.active,
      required this.onBack,
      required this.child});
  final bool active;
  final VoidCallback onBack;
  final Widget child;

  @override
  State<MobileSectionNavigation> createState() =>
      _MobileSectionNavigationState();
}

class _MobileSectionNavigationState extends State<MobileSectionNavigation> {
  double? _start;
  double _distance = 0;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !widget.active,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && widget.active) widget.onBack();
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragDown: (event) {
            _start =
                event.localPosition.dx <= 32 ? event.localPosition.dx : null;
            _distance = 0;
          },
          onHorizontalDragUpdate: (event) {
            if (_start != null) _distance = event.localPosition.dx - _start!;
          },
          onHorizontalDragEnd: (event) {
            if (widget.active &&
                _start != null &&
                (_distance > 64 ||
                    (_distance > 20 && (event.primaryVelocity ?? 0) > 400))) {
              widget.onBack();
            }
          },
          child: widget.child,
        ),
      );
}
