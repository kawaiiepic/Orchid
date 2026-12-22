import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_style.dart';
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

  const OrchidDetailHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.subtitleContent,
    required this.artwork,
    required this.actions,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 540;
          if (narrow) {
            return Column(children: [
              SizedBox.square(
                  dimension: (constraints.maxWidth * .74).clamp(0.0, 340.0),
                  child: CatalogSleeve(elevated: true, child: artwork)),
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
          final artworkSize = (constraints.maxWidth * .24).clamp(160.0, 232.0);
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                    child: Text(eyebrow.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 1.35,
                          fontWeight: FontWeight.w700,
                          color: OrchidStyle.isPaper(context)
                              ? OrchidStyle.libraryAccent
                              : OrchidStyle.violet,
                        ))),
                if (trailing != null) trailing!,
              ]),
              const SizedBox(height: 5),
              Text(title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.foreground,
                    fontSize: (constraints.maxWidth * .05).clamp(32.0, 48.0),
                    letterSpacing: -1.1,
                    height: 1.12,
                    fontWeight: FontWeight.w700,
                  )),
              if (subtitleContent != null || subtitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                subtitleContent ??
                    Text(subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.mutedForeground,
                          fontSize: 16,
                        )),
              ],
              const SizedBox(height: 20),
              actions,
            ],
          );
          final cover = SizedBox(
            width: artworkSize,
            height: artworkSize,
            child: artwork,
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
