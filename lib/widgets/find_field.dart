import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

/// "Find in Album" and similar fields in a desktop toolbar.
class FindField extends StatefulWidget {
  const FindField(
      {super.key,
      required this.placeholder,
      required this.onChanged,
      this.width = 190});
  final String placeholder;
  final ValueChanged<String> onChanged;
  final double width;

  @override
  State<FindField> createState() => _FindFieldState();
}

class _FindFieldState extends State<FindField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = DefaultTextStyle.of(context)
        .style
        .copyWith(fontSize: 14.5, height: 1.25, color: scheme.foreground);
    return Container(
      width: widget.width,
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _focus.hasFocus
            ? scheme.background
            : scheme.foreground.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            width: 3,
            color: _focus.hasFocus
                ? scheme.primary.withValues(alpha: .6)
                : const Color(0x00000000)),
      ),
      child: Row(children: [
        Icon(CupertinoIcons.search, size: 15, color: scheme.mutedForeground),
        const SizedBox(width: 7),
        Expanded(
          child: Stack(alignment: Alignment.centerLeft, children: [
            if (_controller.text.isEmpty)
              IgnorePointer(
                  child: Text(widget.placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(color: scheme.mutedForeground))),
            Semantics(
              label: widget.placeholder,
              child: EditableText(
                controller: _controller,
                focusNode: _focus,
                style: style,
                cursorColor: scheme.primary,
                backgroundCursorColor: scheme.primary,
                selectionColor: scheme.primary.withValues(alpha: .22),
                onChanged: widget.onChanged,
              ),
            ),
          ]),
        ),
        if (_controller.text.isNotEmpty)
          Semantics(
            button: true,
            label: 'Clear',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _controller.clear();
                widget.onChanged('');
              },
              child: Icon(CupertinoIcons.xmark_circle_fill,
                  size: 15, color: scheme.mutedForeground),
            ),
          ),
      ]),
    );
  }
}
