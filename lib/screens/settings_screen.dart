import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart' as cu;
import '../widgets/feature_artwork.dart';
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
      String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: 3),
                Text(subtitle).small().muted(),
              ],
            ),
          ),
          const SizedBox(width: 10),
          glass.GlassSwitch(
            value: value,
            activeColor: OrchidStyle.isPaper(context)
                ? OrchidStyle.libraryAccent
                : OrchidStyle.violet,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title)),
              Text(label?.call(value) ?? value.toStringAsFixed(2))
                  .xSmall()
                  .muted(),
            ],
          ),
          glass.GlassSlider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: OrchidStyle.isPaper(context)
                ? OrchidStyle.libraryAccent
                : OrchidStyle.violet,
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

  Widget _category(int i) {
    const colors = [
      Color(0xFF7950CB),
      Color(0xFF3678C6),
      Color(0xFFBD4278),
      Color(0xFF168374),
      Color(0xFF646879)
    ];
    final scheme = Theme.of(context).colorScheme;
    return cu.CupertinoButton(
        onPressed: () => _openSection(i),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        child: Row(children: [
          Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(colors[i], const Color(0xFFFFFFFF), .25)!,
                        colors[i]
                      ]),
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(_icons[i], color: const Color(0xFFFFFFFF), size: 20)),
          const SizedBox(width: 14),
          Expanded(
              child: Text(_categories[i],
                  style: DefaultTextStyle.of(context).style.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      color: scheme.foreground))),
          if (i == 3 && widget.addons.isNotEmpty)
            Text('${widget.addons.length}',
                style: DefaultTextStyle.of(context)
                    .style
                    .copyWith(color: scheme.mutedForeground)),
          const SizedBox(width: 8),
          Icon(cu.CupertinoIcons.chevron_forward,
              color: scheme.mutedForeground, size: 16),
        ]));
  }

  Widget _settingsList() {
    final a = widget.account;
    final name = a.username ?? a.email ?? 'Petal account';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
          button: true,
          label: 'Account',
          child: GestureDetector(
              onTap: () => _openSection(0),
              child: FeatureArtwork(FeatureArt.profile,
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(children: [
                        ProfileAvatar(account: a, size: 62),
                        const SizedBox(width: 14),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Color(0xFFFFFFFF),
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.6)),
                              const Text('Account',
                                  style: TextStyle(
                                      color: Color(0xE6FFFFFF), fontSize: 15)),
                            ])),
                        const Icon(cu.CupertinoIcons.chevron_forward,
                            color: Color(0xFFFFFFFF), size: 18),
                      ]))))),
      const SizedBox(height: 26),
      const OrchidSectionHeader(title: 'Music', titleSize: 21),
      OrchidGlassPanel(
          radius: 22,
          transparentOnDesktop: false,
          child: Column(children: [
            for (final i in [2, 3, 1]) ...[
              if (i != 2)
                Padding(
                    padding: const EdgeInsets.only(left: 64),
                    child: Container(
                        height: .5,
                        color: Theme.of(context).colorScheme.border)),
              _category(i),
            ]
          ])),
      const SizedBox(height: 24),
      OrchidGlassPanel(
          radius: 22, transparentOnDesktop: false, child: _category(4)),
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
            desktop ? 0 : 12 + MediaQuery.paddingOf(context).top,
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
                OrchidGlassPanel(
                    child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                        if (_discordError != null) ...[
                          const SizedBox(height: 6),
                          Text(_discordError!).small(),
                        ],
                      ]),
                )),
              ],
            ],
            if (currentSection == 2) ...[
              _preview(a),
              const SizedBox(height: 20),
              const OrchidSectionHeader(title: 'Appearance', titleSize: 21),
              OrchidGlassPanel(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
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
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const OrchidSectionHeader(
                  title: 'Timing and type', titleSize: 21),
              OrchidGlassPanel(
                radius: 22,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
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
                      const SizedBox(height: 6),
                      const Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Weight')),
                      const SizedBox(height: 8),
                      SizedBox(
                          width: double.infinity,
                          child: cu.CupertinoSlidingSegmentedControl<int>(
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
                          )),
                    ],
                  ),
                ),
              ),
            ],
            if (currentSection == 3) ...[
              if (desktop) const Text('Sources').large().semiBold(),
              const SizedBox(height: 8),
              const Text('Add an Eclipse source to stream full songs.').muted(),
              const SizedBox(height: 16),
              OrchidGlassPanel(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Built-in').semiBold(),
                      const SizedBox(height: 8),
                      const SizedBox(height: 6),
                      _builtInRow(
                        'iTunes',
                        'Search and 30-second previews',
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(height: 6),
                      _builtInRow(
                        'Spicy Lyrics',
                        'Word and line timing with attribution',
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(height: 6),
                      _switchTile(
                        'Apple Music Animated Artwork',
                        'Play animated covers automatically in Now Playing',
                        _animatedCovers ?? true,
                        (enabled) {
                          setState(() => _animatedCovers = enabled);
                          ArtworkPreference.write(enabled);
                        },
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(height: 6),
                      _builtInRow(
                        'LRCLIB',
                        'Synced lyrics and manual search',
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(height: 6),
                      _builtInRow(
                        'Spotify API',
                        'Song matching for lyrics',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Your sources').semiBold(),
              const SizedBox(height: 8),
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
              const SizedBox(height: 12),
              if (widget.addons.isEmpty)
                const Text('No sources added yet.').muted()
              else
                ...widget.addons.map((a) {
                  final caps = <String>[
                    if (a.manifest.canSearch) 'search',
                    if (a.manifest.canStream) 'stream',
                  ].join(', ');
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OrchidGlassPanel(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.manifest.name).semiBold(),
                                  Text(
                                    '${a.baseUrl}\n$caps · v${a.manifest.version}',
                                  ).small().muted(),
                                ],
                              ),
                            ),
                            GhostButton(
                              onPressed: _adding ? null : () => _removeAddon(a),
                              child: const Text('Remove'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ],
        ],
      );
      if (!desktop) {
        if (desktopPlayer && widget.initialSection == null) return content;
        final title = _section < 0 ? 'Settings' : _categories[_section];
        return MobileSectionNavigation(title: title, child: content);
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 30, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Settings', style: OrchidStyle.heading),
            const SizedBox(height: 28),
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 0, 12),
                          child: Text('PREFERENCES',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .mutedForeground,
                                fontSize: 10,
                                letterSpacing: 2,
                                fontWeight: FontWeight.w700,
                              )),
                        ),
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
                                  height: 42,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: currentSection == i
                                        ? OrchidStyle.violet
                                            .withValues(alpha: 0.16)
                                        : const Color(0x00000000),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(children: [
                                    Icon(_icons[i],
                                        size: 17,
                                        color: currentSection == i
                                            ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                            : Theme.of(context)
                                                .colorScheme
                                                .mutedForeground),
                                    const SizedBox(width: 11),
                                    Expanded(
                                        child: Text(_categories[i],
                                            style: TextStyle(
                                              color: currentSection == i
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .foreground,
                                              fontSize: 13,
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
                        constraints: const BoxConstraints(maxWidth: 860),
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

  Widget _builtInRow(String title, String subtitle) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title),
              const SizedBox(height: 3),
              Text(subtitle).small().muted(),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Icon(cu.CupertinoIcons.check_mark_circled_solid,
            size: 19, color: Theme.of(context).colorScheme.primary),
      ],
    );
  }
}
