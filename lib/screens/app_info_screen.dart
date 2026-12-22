import 'dart:convert';

import 'package:flutter/cupertino.dart' as cu;
import 'package:flutter/foundation.dart' show LicenseRegistry;
import '../widgets/orchid_style.dart';
import '../widgets/mobile_section_navigation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AppInfoScreen extends StatefulWidget {
  const AppInfoScreen({super.key});

  @override
  State<AppInfoScreen> createState() => _AppInfoScreenState();
}

class _AppInfoScreenState extends State<AppInfoScreen> {
  static const repo = 'https://github.com/kawaiiepic/Orchid';
  static const api = 'https://api.github.com/repos/kawaiiepic/Orchid';
  static const branch =
      String.fromEnvironment('ORCHID_BUILD_BRANCH', defaultValue: 'main');
  static const commit = String.fromEnvironment('ORCHID_BUILD_COMMIT');
  static const builtAt = String.fromEnvironment('ORCHID_BUILD_TIME');

  late final Future<PackageInfo> _package;
  late final Future<Object?> _contributors;
  late final Future<Object?> _latest;
  final _client = http.Client();

  @override
  void initState() {
    super.initState();
    _package = PackageInfo.fromPlatform();
    _contributors = _get('$api/contributors');
    _latest = _get('$api/commits/${Uri.encodeComponent(branch)}');
  }

  Future<Object?> _get(String url) async {
    try {
      final response = await _client.get(Uri.parse(url), headers: const {
        'Accept': 'application/vnd.github+json',
      }).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) return jsonDecode(response.body);
    } catch (_) {
      // The page still shows local build information when GitHub is offline.
    }
    return null;
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  String _short(String sha) => sha.length > 7 ? sha.substring(0, 7) : sha;

  Widget _row(String label, IconData icon, VoidCallback action,
      {bool external = true}) {
    final scheme = Theme.of(context).colorScheme;
    return cu.CupertinoButton(
        onPressed: action,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(children: [
          Icon(icon, size: 21, color: scheme.primary),
          const SizedBox(width: 14),
          Expanded(
              child: Text(label,
                  style: DefaultTextStyle.of(context)
                      .style
                      .copyWith(color: scheme.foreground, fontSize: 16))),
          Icon(
              external
                  ? cu.CupertinoIcons.arrow_up_right
                  : cu.CupertinoIcons.chevron_forward,
              size: 15,
              color: scheme.mutedForeground),
        ]));
  }

  Widget _link(String label, IconData icon, String url) =>
      _row(label, icon, () => launchUrl(Uri.parse(url)));

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 14),
        Center(
            child: Image.asset('assets/branding/orchid_icon.png',
                width: 90, height: 90)),
        const SizedBox(height: 12),
        const Text('Orchid',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1)),
        const SizedBox(height: 3),
        FutureBuilder<PackageInfo>(
            future: _package,
            builder: (context, snapshot) {
              final info = snapshot.data;
              return Text(
                      info == null
                          ? (snapshot.hasError
                              ? 'Version unavailable'
                              : 'Loading version…')
                          : 'Version ${info.version} (${info.buildNumber})',
                      textAlign: TextAlign.center)
                  .muted();
            }),
        const SizedBox(height: 26),
        OrchidGlassPanel(
            radius: 22,
            transparentOnDesktop: false,
            child: Column(children: [
              _link("What's New", cu.CupertinoIcons.sparkles, '$repo/releases'),
              _link('Report a Problem',
                  cu.CupertinoIcons.exclamationmark_bubble, '$repo/issues/new'),
              _link('Community on GitHub', LucideIcons.github, repo),
              _link('Support development', cu.CupertinoIcons.heart,
                  'https://github.com/sponsors/kawaiiepic'),
              _row('Open Source Licenses', cu.CupertinoIcons.doc_text,
                  () => pushMobileSection(context, (_) => const _Licenses()),
                  external: false),
            ])),
        const SizedBox(height: 24),
        const OrchidSectionHeader(title: 'Build details', titleSize: 20),
        OrchidGlassPanel(
            radius: 20,
            transparentOnDesktop: false,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
                      child: Text([
                        branch,
                        if (commit.isNotEmpty) _short(commit),
                        if (builtAt.isNotEmpty) builtAt
                      ].join(' · '))
                          .small()
                          .muted()),
                  FutureBuilder<Object?>(
                      future: _latest,
                      builder: (context, snapshot) {
                        final latest = snapshot.data;
                        final sha = latest is Map ? latest['sha'] : null;
                        if (sha is! String) {
                          return Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(snapshot.connectionState ==
                                          ConnectionState.done
                                      ? 'Latest commit unavailable'
                                      : 'Checking latest commit…')
                                  .muted());
                        }
                        return _link(
                            commit == sha
                                ? 'Up to date'
                                : 'Latest commit · ${_short(sha)}',
                            LucideIcons.gitBranch,
                            '$repo/commit/$sha');
                      }),
                ])),
        const SizedBox(height: 24),
        const OrchidSectionHeader(title: 'Contributors', titleSize: 20),
        FutureBuilder<Object?>(
            future: _contributors,
            builder: (context, snapshot) {
              final entries = snapshot.data;
              if (entries is! List || entries.isEmpty) {
                return Text(snapshot.connectionState == ConnectionState.done
                        ? 'Contributors unavailable'
                        : 'Loading contributors…')
                    .muted();
              }
              return OrchidGlassPanel(
                  radius: 20,
                  transparentOnDesktop: false,
                  child: Column(children: [
                    for (final entry in entries.whereType<Map>())
                      if (entry['login'] is String)
                        _link(
                            '${entry['login']} (${entry['contributions'] ?? 0})',
                            cu.CupertinoIcons.person,
                            '$repo/commits?author=${Uri.encodeQueryComponent(entry['login'] as String)}'),
                  ]));
            }),
      ]);
}

class _Licenses extends StatefulWidget {
  const _Licenses();
  @override
  State<_Licenses> createState() => _LicensesState();
}

class _LicensesState extends State<_Licenses> {
  late final _licenses = _read();
  String _query = '';
  Future<Map<String, List<String>>> _read() async {
    final result = <String, List<String>>{};
    await for (final entry in LicenseRegistry.licenses) {
      final body = entry.paragraphs.map((p) => p.text).join('\n\n');
      for (final name in entry.packages) {
        (result[name] ??= []).add(body);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => MobileSectionNavigation(
      title: 'Licenses',
      child: FutureBuilder<Map<String, List<String>>>(
          future: _licenses,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Unable to load licenses.'));
            }
            if (!snapshot.hasData) {
              return const Center(child: OrchidLoadingIndicator());
            }
            final licenses = snapshot.requireData;
            final names = licenses.keys
                .where((key) => key.toLowerCase().contains(_query))
                .toList()
              ..sort();
            return Column(children: [
              Padding(
                  padding: const EdgeInsets.all(16),
                  child: cu.CupertinoSearchTextField(
                      style: DefaultTextStyle.of(context).style.copyWith(
                          color: Theme.of(context).colorScheme.foreground),
                      placeholder: 'Search packages',
                      onChanged: (query) =>
                          setState(() => _query = query.trim().toLowerCase()))),
              Expanded(
                  child: names.isEmpty
                      ? const Center(child: Text('No matching packages'))
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(20, 0, 20,
                              OrchidStyle.playerClearance(context) + 16),
                          itemCount: names.length,
                          itemBuilder: (context, i) {
                            final name = names[i];
                            return cu.CupertinoButton(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                onPressed: () => pushMobileSection(
                                    context,
                                    (_) => MobileSectionNavigation(
                                        title: name,
                                        child: ListView(
                                            padding: EdgeInsets.fromLTRB(
                                                20,
                                                14,
                                                20,
                                                OrchidStyle.playerClearance(
                                                        context) +
                                                    16),
                                            children: [
                                              Text(licenses[name]!.join('\n\n'))
                                            ]))),
                                child: Row(children: [
                                  Expanded(
                                      child: Text(name,
                                          style: DefaultTextStyle.of(context)
                                              .style
                                              .copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .foreground))),
                                  const Icon(cu.CupertinoIcons.chevron_forward,
                                      size: 16)
                                ]));
                          })),
            ]);
          }));
}
