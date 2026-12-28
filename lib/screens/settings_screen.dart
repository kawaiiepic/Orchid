import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart' as cu;
import '../widgets/feature_artwork.dart';
import '../widgets/grouped.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import '../widgets/orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/animated_artwork_service.dart';
import '../services/discord_presence.dart';
import '../services/lyrics_appearance.dart';
import '../services/orchid_account.dart';
import 'app_info_screen.dart';
import 'profile_screen.dart';
import '../widgets/orchid_style.dart';
import '../widgets/mobile_section_navigation.dart';

class SettingsScreen extends StatefulWidget {
  final OrchidAccount account;
  final AddonService addonService;
  final OrchidDiscordPresence discord;
  final List<InstalledAddon> addons;
  final ValueChanged<List<InstalledAddon>> onAddonsChanged;
  final VoidCallback onBack;
  final bool active;
  final int? initialSection;

  const SettingsScreen({
    super.key,
    required this.account,
    required this.addonService,
    required this.discord,
    required this.addons,
    required this.onAddonsChanged,
    required this.onBack,
    this.active = true,
    this.initialSection,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _urlController = TextEditingController();
  String? _discordError;
  bool _savingDiscord = false;
  bool _adding = false;
  bool? _animatedCovers;
  int _section = -1;
  String? _status;
  final _appearance = LyricsAppearance.instance;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection ?? -1;
    ArtworkPreference.read().then((enabled) {
      if (mounted && _animatedCovers == null) {
        setState(() => _animatedCovers = enabled);
      }
    });
    _appearance.load().then((_) {
      if (mounted) setState(() {});
    });
    _appearance.addListener(_onAppearance);
    widget.discord.addListener(_onDiscordChanged);
  }

  void _openSection(int index) {
    if (OrchidStyle.iosDockClearance(context) == 0) {
      setState(() => _section = index);
      return;
    }
    var addons = widget.addons;
    pushMobileSection(
        context,
        (_) => StatefulBuilder(
            builder: (context, refresh) => SettingsScreen(
                  account: widget.account,
                  addonService: widget.addonService,
                  discord: widget.discord,
                  addons: addons,
                  initialSection: index,
                  onBack: () => Navigator.of(context).maybePop(),
                  onAddonsChanged: (next) {
                    refresh(() => addons = next);
                    widget.onAddonsChanged(next);
                  },
                )));
  }

  void _onDiscordChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _saveDiscord(bool enabled) async {
    setState(() {
      _savingDiscord = true;
      _discordError = null;
    });
    try {
      await widget.discord.setEnabled(enabled);
    } catch (_) {
      if (mounted) {
        setState(() => _discordError = 'Could not save Discord settings.');
      }
    } finally {
      if (mounted) setState(() => _savingDiscord = false);
    }
  }

  void _onAppearance() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appearance.removeListener(_onAppearance);
    _urlController.dispose();
    widget.discord.removeListener(_onDiscordChanged);
    super.dispose();
  }

  Future<void> _addAddon() async {
    final url = _urlController.text.trim();
    if (_adding) return;
    if (url.isEmpty) {
      setState(() => _status = 'Enter an add-on URL.');
      return;
    }
    setState(() {
      _adding = true;
      _status = null;
    });
    try {
      final installed = await widget.addonService.fetchAndBuild(url);
      final next = List<InstalledAddon>.from(widget.addons);
      final idx = next.indexWhere(
        (a) =>
            a.baseUrl == installed.baseUrl ||
            a.manifest.id == installed.manifest.id,
      );
      if (idx >= 0) {
        next[idx] = installed;
      } else {
        next.add(installed);
      }
      await widget.addonService.save(next);
      if (!mounted) return;
      widget.onAddonsChanged(next);
      setState(() {
        _urlController.clear();
        _status = 'Added ${installed.manifest.name}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Add failed: $e');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _removeAddon(InstalledAddon addon) async {
    if (_adding) return;
    setState(() {
      _adding = true;
      _status = null;
    });
    try {
      final next =
          widget.addons.where((a) => a.baseUrl != addon.baseUrl).toList();
      await widget.addonService.save(next);
      if (!mounted) return;
      widget.onAddonsChanged(next);
      setState(() => _status = 'Removed ${addon.manifest.name}');
    } catch (_) {
      if (mounted) {
        setState(() =>
            _status = 'Could not remove ${addon.manifest.name}. Try again.');
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Widget _switchTile(
          String title, String subtitle, bool value, ValueChanged<bool> onChanged) =>
      GroupedRow(
          title: title,
          subtitle: subtitle,
          trailing: glass.GlassSwitch(
            value: value,
            activeColor: OrchidStyle.isPhonePlatform
                ? const Color(0xFF34C759)
                : Theme.of(context).colorScheme.primary,
            onChanged: onChanged,
          ));

  Widget _sliderTile(
    String title,
    double value,
    double min,
    double max, {
    int divisions = 20,
    String Function(double)? label,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title)),
              Text(label?.call(value) ?? value.toStringAsFixed(2),
                  style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.mutedForeground)),
            ],
          ),
          glass.GlassSlider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: Theme.of(context).colorScheme.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  static const _categories = [
    'Account',
    'Connections',
    'Lyrics',
    'Sources',
    'App Info'
  ];
  static const _icons = [
    LucideIcons.user,
    LucideIcons.link,
    LucideIcons.music2,
    LucideIcons.radio,
    LucideIcons.info,
  ];

  static const _colors = [
    Color(0xFF8E8E93),
    Color(0xFF007AFF),
    Color(0xFFFF2D55),
    Color(0xFF34C759),
    Color(0xFF8E8E93)
  ];

  Widget _category(int i) => GroupedRow(
      title: _categories[i],
      icon: _icons[i],
      iconColor: _colors[i],
      value: i == 3 && widget.addons.isNotEmpty
          ? '${widget.addons.length}'
          : null,
      onTap: () => _openSection(i));

  Widget _settingsList() {
    final a = widget.account;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
          label: 'Account',
          child: GroupedCard(children: [
            GroupedRow(
                leading: ProfileAvatar(account: a, size: 58),
                title: a.username ?? a.email ?? 'Petal account',
                subtitle: 'Account',
                onTap: () => _openSection(0)),
          ])),
      const SizedBox(height: 28),
      GroupedCard(
          inset: 60, children: [for (final i in [2, 3, 1]) _category(i)]),
      const SizedBox(height: 28),
      GroupedCard(inset: 60, children: [_category(4)]),
    ]);
  }

  Widget _preview(LyricsAppearance a) {
    final size = a.fontSize;
    Widget line(String text, bool active) {
      final style = TextStyle(
          fontSize: size,
          fontWeight: a.weight,
          height: 1.12,
          letterSpacing: -.5,
          color: Color.fromRGBO(255, 255, 255,
              active ? 1 : (.48 * a.inactiveBrightness).clamp(0, 1)),
          shadows: !active || a.simpleMode
              ? null
              : [
                  Shadow(
                      blurRadius: 10 * a.glowScale,
                      color: const Color(0x77FFFFFF))
                ]);
      final label = Text(text,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: a.centered ? TextAlign.center : TextAlign.left);
      if (active || !a.blurEnabled || a.simpleMode) return label;
      return ImageFiltered(
          imageFilter:
              ImageFilter.blur(sigmaX: a.blurScale, sigmaY: a.blurScale),
          child: label);
    }

    return FeatureArtwork(FeatureArt.lyrics,
        child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            child: Column(
                crossAxisAlignment: a.centered
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  line('City lights', false),
                  SizedBox(height: 10 * a.lineSpacingScale),
                  line('In the afterglow', true),
                  SizedBox(height: 10 * a.lineSpacingScale),
                  line('We drift home', false)
                ])));
  }

  Widget _preferencesRail(BuildContext context, bool desktopPlayer,
      {required List<Widget> children}) {
    if (!desktopPlayer) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children);
    }
    return ListView(
      padding:
          EdgeInsets.only(bottom: OrchidStyle.playerClearance(context) + 12),
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _appearance;
    return LayoutBuilder(builder: (context, bounds) {
      final desktop = bounds.maxWidth >= 650 &&
          OrchidStyle.iosDockClearance(context) == 0 &&
          widget.initialSection == null;
      final desktopPlayer = OrchidStyle.iosDockClearance(context) == 0;
      final currentSection = desktop && _section == -1 ? 0 : _section;
      final content = ListView(
        padding: EdgeInsets.fromLTRB(
            desktop ? 4 : 16,
            desktop
                ? 0
                : 12 + (desktopPlayer ? MediaQuery.paddingOf(context).top : 0),
            desktop ? 18 : 16,
            desktop && !desktopPlayer
                ? 100
                : 20 + OrchidStyle.playerClearance(context)),
        children: [
          if (!desktop && _section == -1) ...[
            if (desktopPlayer)
              const Text('Settings', style: OrchidStyle.heading),
            const SizedBox(height: 12),
            _settingsList(),
          ] else ...[
            if (!desktop && desktopPlayer) ...[
              Row(children: [
                Expanded(
                    child: Text(_categories[currentSection],
                        style: OrchidStyle.heading)),
                Button.ghost(
                    onPressed: () => setState(() => _section = -1),
                    child: const Text('Done')),
              ]),
              const SizedBox(height: 14),
            ],
            if (currentSection == 4) const AppInfoScreen(),
            if (currentSection == 0)
              ProfileScreen(
                  account: widget.account, embedded: true, section: 'account'),
            if (currentSection == 1) ...[
              ProfileScreen(
                  account: widget.account,
                  embedded: true,
                  section: 'connections'),
              if (OrchidDiscordPresence.supported) ...[
                const SizedBox(height: 16),
                GroupedCard(footer: _discordError, children: [
                  _switchTile(
                    'Discord Rich Presence',
                    widget.discord.status,
                    widget.discord.enabled,
                    (value) {
                      if (!_savingDiscord && widget.discord.loaded) {
                        _saveDiscord(value);
                      }
                    },
                  ),
                ]),
              ],
            ],
            if (currentSection == 2) ...[
              _preview(a),
              const SizedBox(height: 20),
              GroupedCard(header: 'Appearance', children: [
                      _switchTile(
                        'Simple Lyrics Mode',
                        'Softer fill, no glow, milder motion',
                        a.simpleMode,
                        (v) => a.update((x) => x.simpleMode = v),
                      ),
                      _switchTile(
                        'Centered lyrics',
                        'Center-align every line',
                        a.centered,
                        (v) => a.update((x) => x.centered = v),
                      ),
                      _switchTile(
                        'Distance blur',
                        'Blur lines away from the active one',
                        a.blurEnabled,
                        (v) => a.update((x) => x.blurEnabled = v),
                      ),
                      _switchTile(
                        'Show translations',
                        'Under each line when available',
                        a.showTranslations,
                        (v) => a.update((x) => x.showTranslations = v),
                      ),
                      _switchTile(
                        'Show transliteration',
                        'Romanized syllables when available',
                        a.showTransliteration,
                        (v) => a.update((x) => x.showTransliteration = v),
                      ),
                      _switchTile(
                        'Skip unsynced tracks',
                        'Auto-skip when lyrics have no timing',
                        a.skipUnsynced,
                        (v) => a.update((x) => x.skipUnsynced = v),
                      ),
                      _switchTile(
                        'Big artwork mode',
                        'Prefer large cover + current line in full player',
                        a.bigArtworkMode,
                        (v) => a.update((x) => x.bigArtworkMode = v),
                      ),
                    ]),
              const SizedBox(height: 22),
              GroupedCard(header: 'Timing and Type', children: [
                      _sliderTile(
                        'Lyrics timing',
                        a.timingLeadMs.toDouble(),
                        -2000,
                        2000,
                        divisions: 80,
                        label: (v) => v.round() == 0
                            ? 'Original'
                            : '${v.abs().round()} ms ${v > 0 ? 'earlier' : 'later'}',
                        onChanged: (v) =>
                            a.update((x) => x.timingLeadMs = v.round()),
                      ),
                      _sliderTile(
                        'Font size',
                        a.fontSize,
                        14,
                        36,
                        divisions: 22,
                        label: (v) => v.round().toString(),
                        onChanged: (v) => a.update((x) => x.fontSize = v),
                      ),
                      _sliderTile(
                        'Glow strength',
                        a.glowScale,
                        0,
                        2,
                        onChanged: (v) => a.update((x) => x.glowScale = v),
                      ),
                      _sliderTile(
                        'Blur strength',
                        a.blurScale,
                        0,
                        2,
                        onChanged: (v) => a.update((x) => x.blurScale = v),
                      ),
                      _sliderTile(
                        'Inactive brightness',
                        a.inactiveBrightness,
                        0.5,
                        1.5,
                        onChanged: (v) =>
                            a.update((x) => x.inactiveBrightness = v),
                      ),
                      _sliderTile(
                        'Line spacing',
                        a.lineSpacingScale,
                        0.5,
                        2,
                        onChanged: (v) =>
                            a.update((x) => x.lineSpacingScale = v),
                      ),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                      const Text('Weight'),
                      const SizedBox(height: 8),
                      cu.CupertinoSlidingSegmentedControl<int>(
                            groupValue: a.weightIndex,
                            children: {
                              for (final (i, label)
                                  in ['Medium', 'Semibold', 'Bold'].indexed)
                                i: Text(label,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: [
                                          FontWeight.w500,
                                          FontWeight.w600,
                                          FontWeight.w700
                                        ][i],
                                        color: Theme.of(context)
                                            .colorScheme
                                            .foreground))
                            },
                            thumbColor:
                                Theme.of(context).colorScheme.background,
                            onValueChanged: (i) {
                              if (i != null) a.update((x) => x.weightIndex = i);
                            },
                          ),
                      ])),
                    ]),
            ],
            if (currentSection == 3) ...[
              GroupedCard(
                header: 'Built-in',
                children: [
                  _builtInRow('iTunes', 'Search and 30-second previews'),
                  _builtInRow(
                      'Spicy Lyrics', 'Word and line timing with attribution'),
                  _builtInRow('LRCLIB', 'Synced lyrics and manual search'),
                  _builtInRow('Spotify API', 'Playlist import'),
                  _switchTile(
                    'Apple Music Animated Artwork',
                    'Play animated covers automatically in Now Playing',
                    _animatedCovers ?? true,
                    (enabled) {
                      setState(() => _animatedCovers = enabled);
                      ArtworkPreference.write(enabled);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              GroupedCard(
                  header: 'Your sources',
                  footer: 'Add an Eclipse source to stream full songs.',
                  children: [
                    if (widget.addons.isEmpty)
                      const GroupedRow(title: 'No sources added yet.')
                    else
                      for (final a in widget.addons)
                        GroupedRow(
                          title: a.manifest.name,
                          subtitle: '${a.baseUrl}\n${[
                            if (a.manifest.canSearch) 'search',
                            if (a.manifest.canStream) 'stream',
                          ].join(', ')} · v${a.manifest.version}',
                          trailing: Semantics(
                              button: true,
                              child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap:
                                      _adding ? null : () => _removeAddon(a),
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      child: Text('Remove',
                                          style: TextStyle(
                                              fontSize: 15,
                                              color: OrchidStyle.destructive(
                                                  context)))))),
                        ),
                  ]),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OrchidAdaptiveControls.input(
                      context,
                      controller: _urlController,
                      enabled: !_adding,
                      placeholder: 'Add-on URL',
                      onSubmitted: (_) => _addAddon(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OrchidAdaptiveControls.button(
                    prominent: true,
                    onPressed: _adding ? null : _addAddon,
                    child: Text(_adding ? '…' : 'Add'),
                  ),
                ],
              ),
              if (_status != null) ...[
                const SizedBox(height: 8),
                Text(_status!).small().muted(),
              ],
            ],
          ],
        ],
      );
      if (!desktop) {
        if (desktopPlayer && widget.initialSection == null) return content;
        final title = _section < 0 ? 'Settings' : _categories[_section];
        return ColoredBox(
            color: groupedBackground(context),
            child: MobileSectionNavigation(title: title, child: content));
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(26, 22, 26, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Settings', style: OrchidStyle.heading),
            const SizedBox(height: 20),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 198,
                    child: _preferencesRail(
                      context,
                      desktopPlayer,
                      children: [
                        for (var i = 0; i < _categories.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _section = i),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: currentSection == i
                                        ? Theme.of(context)
                                            .colorScheme
                                            .foreground
                                            .withValues(alpha: .1)
                                        : const Color(0x00000000),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(children: [
                                    Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                            color: _colors[i],
                                            borderRadius:
                                                BorderRadius.circular(6)),
                                        child: Icon(_icons[i],
                                            size: 13,
                                            color: const Color(0xFFFFFFFF))),
                                    const SizedBox(width: 11),
                                    Expanded(
                                        child: Text(_categories[i],
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: currentSection == i
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ))),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 26),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: content,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _builtInRow(String title, String subtitle) => GroupedRow(
      title: title,
      subtitle: subtitle,
      trailing: Icon(cu.CupertinoIcons.check_mark,
          size: 17, color: Theme.of(context).colorScheme.primary));
}
