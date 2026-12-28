import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';

const addon = InstalledAddon(
  baseUrl: 'https://addon.test/config',
  manifest: AddonManifest(
      id: 'addon',
      name: 'Test add-on',
      version: '1',
      resources: ['search', 'stream']),
);

const catalog = TrackResult(
    id: 'unrelated',
    title: "Don't Get Too Far",
    artist: 'Another artist',
    sourceId: 'catalog',
    sourceName: 'Catalog');

http.Response response(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  test('confirms a lyric phrase and promotes the playable add-on result',
      () async {
    final client = MockClient((request) async {
      if (request.url.host == 'itunes.apple.com') {
        return response({
          'results': [
            {
              'wrapperType': 'track',
              'kind': 'song',
              'trackId': 42,
              'trackName': 'Alligator Skin Boots',
              'artistName': 'McCafferty'
            },
          ]
        });
      }
      if (request.url.host == 'lrclib.net') {
        expect(
            request.url.queryParameters['track_name'], 'Alligator Skin Boots');
        return response([
          {
            'trackName': 'Alligator Skin Boots',
            'artistName': 'McCafferty',
            'plainLyrics': 'Alcoholics don’t get far'
          },
        ]);
      }
      expect(request.url.path, '/config/search');
      return response({
        'tracks': [
          {
            'id': 'weak',
            'title': "Don't Get Too Far",
            'artist': 'Another artist'
          },
          {
            'id': 'playable',
            'title': 'Alligator Skin Boots',
            'artist': 'McCafferty'
          },
        ]
      });
    });
    addTearDown(client.close);
    final found = await AddonService(client: client)
        .searchCatalogSongs('alcoholics dont get far', [addon], [catalog]);
    expect(found.first.title, 'Alligator Skin Boots');
    expect(found.first.id, 'playable');
    expect(found.first.fromStreamAddon, isTrue);
    expect(found.where((track) => track.title == 'Alligator Skin Boots'),
        hasLength(1));
  });

  test('direct song searches include add-ons without asking for lyrics',
      () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'addon.test');
      return response({
        'tracks': [
          {
            'id': 'playable',
            'title': "Don't Get Too Far",
            'artist': 'Another artist'
          },
        ]
      });
    });
    addTearDown(client.close);
    final found = await AddonService(client: client)
        .searchCatalogSongs('dont get too far', [addon], [catalog]);
    expect(found.single.id, 'playable');
  });

  test('one song from the catalog and an add-on is listed once', () async {
    final client = MockClient((request) async => response({
          'tracks': [
            {'id': 'a', 'title': 'cryin too much', 'artist': 'sadeyes',
              'duration': 151},
            {'id': 'b', 'title': 'Cryin Too Much (Slowed)', 'artist': 'sadeyes'},
          ]
        }));
    addTearDown(client.close);
    final found = await AddonService(client: client)
        .searchCatalogSongs('cryin too much', [addon], const [
      TrackResult(
          id: '1', title: 'Cryin Too Much (feat. Koi & LiL Xtra)',
          artist: 'sadeyes', duration: 152,
          sourceId: 'apple-music', sourceName: 'Apple Music'),
    ]);
    expect(found.map((track) => track.id), ['a', 'b']);
  });
}
