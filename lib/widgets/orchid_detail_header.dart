import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'catalog_surfaces.dart';

/// Shared, responsive header for album, artist, and song detail pages.
class OrchidDetailHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget? subtitleContent;
  final Widget artwork;
  final Widget actions;
  final Widget? trailing;

  /// Opens the artist or creator named in [subtitle].
  final VoidCallback? onSubtitle;
  final bool accentSubtitle;

  const OrchidDetailHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.subtitleContent,
    required this.artwork,
    required this.actions,
    this.trailing,
    this.onSubtitle,
    this.accentSubtitle = false,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 540;
          if (narrow) {
            return Column(children: [
              SizedBox.square(
                  dimension: (constraints.maxWidth * .74).clamp(0.0, 340.0),
                  child: CatalogSleeve(child: artwork)),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 27,
                      letterSpacing: -.55,
                      height: 1.1,
                      color: Theme.of(context).colorScheme.foreground,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              subtitleContent ??
                  Text(subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 16,
                          color:
                              Theme.of(context).colorScheme.mutedForeground)),
              const SizedBox(height: 14),
              Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [actions, if (trailing != null) trailing!]),
            ]);
          }
          final artworkSize = (constraints.maxWidth * .28).clamp(170.0, 270.0);
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.foreground,
                    fontSize: (constraints.maxWidth * .036).clamp(24.0, 29.0),
                    letterSpacing: -.7,
                    height: 1.12,
                    fontWeight: FontWeight.w700,
                  )),
              if (subtitleContent != null || subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                subtitleContent ??
                    Semantics(
                      button: onSubtitle != null,
                      child: MouseRegion(
                        cursor: onSubtitle == null
                            ? MouseCursor.defer
                            : SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: onSubtitle,
                          child: Text(subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: accentSubtitle || onSubtitle != null
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.foreground,
                                fontSize: 21,
                                height: 1.2,
                                letterSpacing: -.3,
                              )),
                        ),
                      ),
                    ),
              ],
              const SizedBox(height: 6),
              if (eyebrow.isNotEmpty) Text(eyebrow,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.mutedForeground)),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: actions),
                if (trailing != null) trailing!,
              ]),
            ],
          );
          final cover = SizedBox(
            width: artworkSize,
            height: artworkSize,
            child: CatalogSleeve(radius: 10, child: artwork),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              cover,
              const SizedBox(width: 26),
              Expanded(child: details),
            ],
          );
        },
      );
}
