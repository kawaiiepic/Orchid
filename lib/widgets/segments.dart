import 'package:shadcn_flutter/shadcn_flutter.dart';

/// Pill-shaped segmented control with a neutral selected segment.
class OrchidSegments extends StatelessWidget {
  const OrchidSegments(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onSelect,
      this.expand = false});
  final List<String> labels;
  final String selected;
  final ValueChanged<String> onSelect;

  /// Fill the available width with equal segments.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    Widget segment(String label) {
      final on = label == selected;
      return Semantics(
          button: true,
          selected: on,
          child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(label),
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: expand ? 36 : 28,
                      alignment: expand ? Alignment.center : null,
                      padding: EdgeInsets.symmetric(
                          horizontal: expand ? 4 : 14,
                          vertical: expand ? 0 : 5),
                      decoration: BoxDecoration(
                          color: on
                              ? (light
                                  ? const Color(0xFFFFFFFF)
                                  : const Color(0xFF636366))
                              : const Color(0x00FFFFFF),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  on ? FontWeight.w600 : FontWeight.w500,
                              color: scheme.foreground))))));
    }

    return Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: scheme.foreground.withValues(alpha: light ? .07 : .12),
            borderRadius: BorderRadius.circular(23)),
        child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              for (final label in labels)
                expand ? Expanded(child: segment(label)) : segment(label)
            ]));
  }
}
