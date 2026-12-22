import 'package:flutter/cupertino.dart' as ios;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'orchid_style.dart';

/// The search control stays separate from the navigation and playback pills.
class MobileMusicDock extends StatelessWidget {
  const MobileMusicDock({
    super.key,
    required this.page,
    required this.onSelect,
    required this.onCompactLeading,
    required this.compact,
    this.light = false,
    this.player,
  });

  final int page;
  final ValueChanged<int> onSelect;
  final VoidCallback onCompactLeading;
  final bool compact;
  final bool light;
  Color get _label => light ? OrchidStyle.libraryLabel : OrchidStyle.musicText;
  Color get _accent =>
      light ? OrchidStyle.libraryAccent : OrchidStyle.musicAccent;
  glass.LiquidGlassSettings get _settings =>
      light ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings;
  final Widget? player;

  static const tabs = [
    (page: 0, label: 'Home', icon: ios.CupertinoIcons.house_fill),
    (page: 3, label: 'New', icon: ios.CupertinoIcons.square_grid_2x2_fill),
    (
      page: 6,
      label: 'Radio',
      icon: ios.CupertinoIcons.antenna_radiowaves_left_right
    ),
    (page: 2, label: 'Library', icon: ios.CupertinoIcons.music_albums_fill),
  ];

  @override
  Widget build(BuildContext context) {
    final selectedIndex = tabs.indexWhere((tab) => tab.page == page);
    final current = tabs[selectedIndex < 0 ? 0 : selectedIndex];
    final search = _circle(
        ios.CupertinoIcons.search, 'Search', page == 1, () => onSelect(1));
    if (compact && player != null) {
      return Row(children: [
        _circle(current.icon, 'Show navigation', false, onCompactLeading),
        const SizedBox(width: 8),
        Expanded(child: player!),
        const SizedBox(width: 8),
        search,
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (player != null) ...[player!, const SizedBox(height: 8)],
      Row(children: [
        Expanded(
          child: glass.GlassTabBar.bottom(
            selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
            showIndicator: selectedIndex >= 0,
            onTabSelected: (index) => onSelect(tabs[index].page),
            horizontalPadding: 0,
            verticalPadding: 0,
            barHeight: 56,
            barBorderRadius: 28,
            iconLabelSpacing: 2,
            iconSize: MediaQuery.sizeOf(context).width < 350 ? 20 : 23,
            selectedIconColor: selectedIndex < 0 ? _label : _accent,
            selectedLabelColor: selectedIndex < 0 ? _label : _accent,
            unselectedIconColor: _label,
            unselectedLabelColor: _label,
            indicatorColor: _accent.withValues(alpha: light ? .12 : .20),
            glowOpacity: OrchidStyle.liquid(context) ? .16 : 0,
            quality: glass.GlassQuality.premium,
            backgroundQuality: glass.GlassQuality.premium,
            settings: _settings,
            tabs: [
              for (final tab in tabs)
                glass.GlassTab(icon: Icon(tab.icon), label: tab.label),
            ],
          ),
        ),
        const SizedBox(width: 8),
        search,
      ]),
    ]);
  }

  Widget _circle(
          IconData icon, String label, bool selected, VoidCallback onTap) =>
      Semantics(
        button: true,
        selected: selected,
        label: label,
        child: glass.GlassButton(
          icon: Icon(icon, size: 23, color: selected ? _accent : _label),
          onTap: onTap,
          width: 56,
          height: 56,
          useOwnLayer: true,
          quality: glass.GlassQuality.premium,
          settings: _settings,
          shape: const glass.LiquidOval(),
          style: glass.GlassButtonStyle.filled,
        ),
      );
}
