import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_style.dart';

/// Keep each level alive under the next one. Cupertino's own pop recognizer
/// drives both the incoming page and the previous page during an edge drag.
Future<void> pushMobileSection(BuildContext context, WidgetBuilder builder,
    {String? name}) async {
  await Navigator.of(context).push(CupertinoPageRoute<void>(
    settings: RouteSettings(name: name),
    builder: (context) => OrchidMusicSurface(child: Builder(builder: builder)),
  ));
}

/// Only pushed pages have a back button. The tab roots remain uncluttered.
class MobileSectionNavigation extends StatelessWidget {
  const MobileSectionNavigation({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.accessory,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final Widget? accessory;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Row(children: [
              Semantics(
                  label: 'Back',
                  button: true,
                  child: OrchidBackButton(
                      onPressed: () => Navigator.of(context).maybePop())),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.7))),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ]),
          ),
          if (accessory != null) accessory!,
          Expanded(child: child),
        ]),
      );
}
