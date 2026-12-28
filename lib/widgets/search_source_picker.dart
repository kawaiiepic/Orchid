import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import 'content_drawer.dart';
import 'orchid_style.dart';
import 'playback_source.dart';
import 'player_glass.dart';

/// Where search looks for songs: everywhere, in Apple Music, or in one add-on,
/// which is known by its address.
abstract final class SearchSource {
  static const all = '';
  static const apple = 'apple-music';

  static List<InstalledAddon> searchable(List<InstalledAddon> addons) =>
      addons.where((addon) => addon.manifest.canSearch).toList();

  /// The saved choice, or [all] once its add-on is gone.
  static String current(String saved, List<InstalledAddon> addons) {
    final options = searchable(addons);
    return options.isNotEmpty && saved == apple ||
            options.any((addon) => addon.baseUrl == saved)
        ? saved
        : all;
  }

  static String name(String source, List<InstalledAddon> addons) =>
      switch (source) {
        all => 'All sources',
        apple => 'Apple Music',
        _ => addons.firstWhere((a) => a.baseUrl == source).manifest.name,
      };
}

/// The filter that opens the list of sources.
class SearchSourceChip extends StatelessWidget {
  const SearchSourceChip({
    super.key,
    required this.source,
    required this.addons,
    required this.onChanged,
  });

  final String source;
  final List<InstalledAddon> addons;
  final ValueChanged<String> onChanged;

  void _open(BuildContext context) {
    final options = [
      SearchSource.all,
      for (final addon in SearchSource.searchable(addons)) addon.baseUrl,
      SearchSource.apple,
    ];
    final screen = MediaQuery.sizeOf(context).height;
    final height =
        57 * options.length + 100 + MediaQuery.viewPaddingOf(context).bottom;
    showOrchidActionDrawer(
      context,
      maxHeightFraction: height / screen,
      builder: (context, close) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Text('Search Songs In',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFFFFFFF))),
          ),
          PlayerGlass(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final option in options)
                Semantics(
                  button: true,
                  selected: option == source,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      close();
                      if (option != source) onChanged(option);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 16),
                      child: Row(children: [
                        _icon(option, 21, OrchidStyle.musicText),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(SearchSource.name(option, addons),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15, color: Color(0xFFF7F0FF))),
                        ),
                        if (option == source)
                          const Icon(LucideIcons.check,
                              size: 19, color: Color(0xFFFFFFFF)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _icon(String option, double size, Color color) =>
      option == SearchSource.all
          ? Icon(LucideIcons.layers, size: size, color: color)
          : ExcludeSemantics(
              child: SourceIcon(SearchSource.name(option, addons), size: size));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = SearchSource.name(source, addons);
    return Semantics(
      button: true,
      label: 'Search songs in $name',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
              color: scheme.muted, borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _icon(source, 16, scheme.foreground),
            // Everywhere is the usual choice, so it only takes an icon.
            if (source != SearchSource.all) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w500)),
              ),
            ],
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown,
                size: 14, color: scheme.mutedForeground),
          ]),
        ),
      ),
    );
  }
}
