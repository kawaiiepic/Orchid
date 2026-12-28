import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/search_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/search_source_picker.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

InstalledAddon _addon(String name) => InstalledAddon(
    baseUrl: 'https://${name.toLowerCase()}.test',
    manifest: AddonManifest(
        id: name, name: name, version: '1', resources: const ['search', 'stream']));

class _Account extends OrchidAccount {
  int searches = 0;
  @override
  Future<Map<String, dynamic>> searchAppleCatalog(String query) async {
    searches++;
    return {
      'tracks': [{'id': '1', 'title': 'Moon Apple', 'artist': 'Rose'}],
      'artists': [{'id': '2', 'name': 'Moon Artist'}],
    };
  }
}

void main() {
  testWidgets('songs come only from the picked source, which is remembered',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1600);
    final asked = <String>[];
    var broken = false;
    final client = MockClient((request) async {
      asked.add(request.url.host);
      if (broken) return http.Response('{}', 403);
      final name = request.url.host.split('.').first;
      return http.Response(jsonEncode({
        'tracks': [{'id': name, 'title': 'Moon $name', 'artist': 'Rose'}]
      }), 200);
    });
    addTearDown(client.close);
    final account = _Account();
    final service = PlayerService(addonService: AddonService(client: client));
    addTearDown(service.dispose);
    Future<void> show(List<InstalledAddon> addons) async {
      await tester.pumpWidget(ShadcnApp(home: SearchScreen(
          key: UniqueKey(), header: const SizedBox.shrink(), account: account,
          player: service, library: MusicLibrary(), addons: addons,
          addonService: service.addonService)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'moon');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }
    Future<void> pick(String name) async {
      asked.clear();
      await tester.tap(find.byType(SearchSourceChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }
    void songs(List<String> shown) {
      for (final name in ['Apple', 'aero', 'other']) {
        expect(find.text('Moon $name'),
            shown.contains(name) ? findsOneWidget : findsNothing);
      }
    }

    final addons = [_addon('Aero'), _addon('Other')];
    await show(addons);
    songs(['Apple', 'aero', 'other']);
    await pick('Apple Music');
    songs(['Apple']);
    expect(asked, isEmpty);
    await pick('Aero');
    songs(['aero']);
    expect(asked, everyElement('aero.test'));
    expect(find.text('Moon Artist'), findsOneWidget);

    final before = account.searches;
    await tester.tap(find.text('Tracks').first);
    await tester.pumpAndSettle();
    songs(['aero']);
    expect(account.searches, before);

    await show(addons);
    songs(['aero']);
    broken = true;
    await tester.enterText(find.byType(EditableText), 'moon two');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    songs([]);
    expect(find.text('Aero could not search. Try another source.'),
        findsOneWidget);

    broken = false;
    await show([addons.last]);
    songs(['Apple', 'other']);
    await show(const []);
    expect(find.byType(SearchSourceChip), findsNothing);
    songs(['Apple']);
    expect(tester.takeException(), isNull);
  });
}
