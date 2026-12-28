import 'grouped.dart';
import 'orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'content_drawer.dart';

/// A contextual ellipsis for media cards. It stays invisible until a mouse
/// hovers the card, while touch users can open the same menu by long-pressing.
class OrchidHoverAction {
  final String label;
  final IconData icon;
  final VoidCallback onSelected;

  /// Drawn in red, for actions that remove something for good.
  final bool destructive;

  const OrchidHoverAction(this.label, this.icon, this.onSelected,
      {this.destructive = false});
}

class OrchidHoverMenu extends StatefulWidget {
  final Widget child;
  final List<OrchidHoverAction> actions;
  final bool showHoverButton;
  final bool openOnTap;

  const OrchidHoverMenu({
    super.key,
    required this.child,
    required this.actions,
    this.showHoverButton = true,
    this.openOnTap = false,
  });

  @override
  State<OrchidHoverMenu> createState() => _OrchidHoverMenuState();
}

class _OrchidHoverMenuState extends State<OrchidHoverMenu> {
  bool _hovered = false;
  OverlayEntry? _entry;

  void _close() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  void _open({Offset? at}) {
    if (widget.actions.isEmpty) return;
    if (MediaQuery.sizeOf(context).width < 850) {
      _openMobileSheet();
      return;
    }
    _close();
    final object = context.findRenderObject();
    if (object is! RenderBox) return;
    // The overlay can sit beside the sidebar, so measure from its own corner.
    final overlay = Overlay.of(context);
    final pane = overlay.context.findRenderObject() as RenderBox;
    final origin = object.localToGlobal(Offset.zero, ancestor: pane);
    final screen = pane.size;
    if (at != null) at = pane.globalToLocal(at);
    const width = 212.0;
    final left = ((at?.dx ?? (origin.dx + object.size.width)) - width)
      .clamp(8.0, (screen.width - width - 8).clamp(8.0, double.infinity))
      .toDouble();
    final height = widget.actions.length * 32.0 + 12.0;
    final top = (at?.dy ?? (origin.dy + 40))
      .clamp(8.0, (screen.height - height - 8).clamp(8.0, double.infinity))
      .toDouble();
    _entry = OverlayEntry(builder: (context) => Stack(children: [
      Positioned.fill(child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: _close)),
      Positioned(
        left: left, top: top, width: width,
        // The pane's barrier does not reach the sidebar or player bar.
        child: TapRegion(onTapOutside: (_) => _close(), child: MenuSurface(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final action in widget.actions)
                MenuRow(action.label, action.icon, () {
                  _close();
                  action.onSelected();
                }, destructive: action.destructive),
            ]),
          ),
        )),
      ),
    ]));
    overlay.insert(_entry!);
  }

  void _openMobileSheet() {
    final height = 56 * widget.actions.length + 52 + MediaQuery.viewPaddingOf(context).bottom;
    showOrchidActionDrawer(
      context,
      maxHeightFraction: height / MediaQuery.sizeOf(context).height,
      builder: (drawerContext, close) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
        children: [SheetCard(child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final action in widget.actions)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                close();
                action.onSelected();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 16),
                child: Row(children: [
                  Icon(action.icon, size: 21, color: action.destructive
                      ? OrchidStyle.destructive(context)
                      : Theme.of(context).colorScheme.foreground),
                  const SizedBox(width: 16),
                  Expanded(child: Text(action.label,
                    style: TextStyle(
                      fontSize: 16, color: action.destructive
                          ? OrchidStyle.destructive(context)
                          : Theme.of(context).colorScheme.foreground))),
                ]),
              ),
            ),
        ]))],
      ),
    );
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) { if (mounted) setState(() => _hovered = true); },
    onExit: (_) { if (mounted) setState(() => _hovered = false); },
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: () => _open(),
      onTap: widget.openOnTap ? () => _open() : null,
      onSecondaryTapDown: (details) => _open(at: details.globalPosition),
      child: Stack(children: [
        // Keep the button's name from merging into the text beside it.
        widget.openOnTap
            ? Semantics(container: true, child: widget.child) : widget.child,
        if (widget.showHoverButton) Positioned(
          right: 4, top: 4,
          child: IgnorePointer(
            ignoring: !(_hovered || MediaQuery.sizeOf(context).width < 850),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: (_hovered || MediaQuery.sizeOf(context).width < 850)
                  ? 1 : 0,
              child: IconButton.ghost(
                onPressed: _open,
                icon: const Icon(LucideIcons.ellipsis, size: 19),
              ),
            ),
          ),
        ),
      ]),
    ),
  );
}
