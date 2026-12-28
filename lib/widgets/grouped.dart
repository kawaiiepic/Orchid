import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'orchid_style.dart';

/// Page colour behind [GroupedCard]s on phones.
Color groupedBackground(BuildContext context) => OrchidStyle.isPaper(context)
    ? const Color(0xFFF2F2F7)
    : Theme.of(context).colorScheme.background;

/// Inset rounded list with hairlines between rows, as in system settings.
class GroupedCard extends StatelessWidget {
  const GroupedCard(
      {super.key,
      required this.children,
      this.header,
      this.footer,
      this.inset = 16,
      this.filled = false});

  /// For pages without a [groupedBackground], where white would not show.
  final bool filled;
  final List<Widget> children;
  final String? header;
  final String? footer;

  /// Where hairlines start, so they line up with the text.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = OrchidStyle.iosDockClearance(context) > 0;
    final muted = TextStyle(fontSize: 14, color: scheme.mutedForeground);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (header != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(header!,
                style: TextStyle(
                    fontSize: phone ? 17 : 15,
                    fontWeight: FontWeight.w600,
                    color:
                        phone ? scheme.mutedForeground : scheme.foreground))),
      ClipRRect(
        borderRadius: BorderRadius.circular(phone ? 24 : 12),
        child: ColoredBox(
          color: OrchidStyle.isPaper(context)
              ? (phone && !filled
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFFF5F5F7))
              : (phone ? const Color(0xFF1C1C1E) : const Color(0xFF29292B)),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    Padding(
                        padding: EdgeInsets.only(left: inset, right: 16),
                        child: SizedBox(
                            height: .6,
                            child: ColoredBox(
                                color: scheme.foreground
                                    .withValues(alpha: .12)))),
                  child,
                ]
              ]),
        ),
      ),
      if (footer != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(footer!, style: muted)),
    ]);
  }
}

/// One line of a [GroupedCard].
class GroupedRow extends StatelessWidget {
  const GroupedRow(
      {super.key,
      required this.title,
      this.subtitle,
      this.leading,
      this.icon,
      this.iconColor,
      this.value,
      this.trailing,
      this.onTap,
      this.color,
      this.external = false});
  final String title;
  final String? subtitle;
  final Widget? leading;
  final IconData? icon;

  /// Tile behind [icon]. Without one the icon is drawn in the accent colour.
  final Color? iconColor;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Colours the title of an action, such as Sign Out.
  final Color? color;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = OrchidStyle.iosDockClearance(context) > 0;
    final row = Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: phone ? 13 : 10),
      child: Row(children: [
        if (leading != null) ...[
          leading!,
          const SizedBox(width: 14)
        ] else if (icon != null) ...[
          if (iconColor == null)
            Icon(icon, size: 21, color: scheme.primary)
          else
            Container(
                width: phone ? 30 : 24,
                height: phone ? 30 : 24,
                decoration: BoxDecoration(
                    color: iconColor,
                    borderRadius: BorderRadius.circular(phone ? 8 : 6)),
                child: Icon(icon,
                    size: phone ? 18 : 15, color: const Color(0xFFFFFFFF))),
          const SizedBox(width: 14),
        ],
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
              Text(title,
                  style: TextStyle(
                      fontSize: phone ? 18 : 15,
                      color: color ?? scheme.foreground)),
              if (subtitle != null)
                Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        style: TextStyle(
                            fontSize: phone ? 14.5 : 13,
                            color: scheme.mutedForeground))),
            ])),
        if (value != null)
          Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(value!,
                  style: TextStyle(
                      fontSize: phone ? 18 : 15,
                      color: scheme.mutedForeground))),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        if (trailing == null && onTap != null && color == null)
          Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                  external
                      ? CupertinoIcons.arrow_up_right
                      : CupertinoIcons.chevron_forward,
                  size: 15,
                  color: scheme.mutedForeground.withValues(alpha: .7))),
      ]),
    );
    if (onTap == null) return row;
    return Semantics(
        button: true,
        child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque, onTap: onTap, child: row)));
  }
}

/// Frosted menu and dialog background that follows the system appearance.
class MenuSurface extends StatelessWidget {
  const MenuSurface(
      {super.key, required this.child, this.radius = 13, this.solid = false});
  final Widget child;
  final double radius;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final light = OrchidStyle.isPaper(context);
    final corners = BorderRadius.circular(radius);
    final plain = solid || MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: corners, boxShadow: [
        BoxShadow(
            color: Color(light ? 0x33000000 : 0x80000000),
            blurRadius: solid ? 44 : 26,
            offset: Offset(0, solid ? 16 : 9)),
      ]),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          enabled: !plain,
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: DecoratedBox(
            decoration: BoxDecoration(
                borderRadius: corners,
                color: light
                    ? Color(plain ? 0xFFFFFFFF : 0xEBF9F9FA)
                    : Color(plain ? 0xFF2A2A2C : 0xE62C2C2F),
                border: Border.all(
                    width: .7,
                    color: Color(light ? 0x1A000000 : 0x2BFFFFFF))),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A line of a desktop menu, highlighted in blue under the pointer.
class MenuRow extends StatefulWidget {
  const MenuRow(this.label, this.icon, this.onTap,
      {super.key, this.destructive = false});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool destructive;

  @override
  State<MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<MenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = _hovered
        ? const Color(0xFFFFFFFF)
        : widget.destructive
            ? OrchidStyle.destructive(context)
            : scheme.foreground;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
                color: _hovered ? scheme.primary : null,
                borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 16, color: color),
                const SizedBox(width: 10),
              ],
              Expanded(
                  child: Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, color: color))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Translucent group of actions inside a bottom sheet.
class SheetCard extends StatelessWidget {
  const SheetCard(
      {super.key, required this.child, this.radius = 22, this.filled = false});

  /// For use directly on a page, where white on white would not show.
  final bool filled;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          color: OrchidStyle.isPaper(context)
              ? Color(filled ? 0xFFF2F2F7 : 0xD9FFFFFF)
              : const Color(0x1FFFFFFF),
          borderRadius: BorderRadius.circular(radius)),
      child: child);
}
