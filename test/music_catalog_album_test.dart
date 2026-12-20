import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/music_catalog_service.dart';

void main() {
  const artist = 'Lil Peep';
  const title = 'ghost boy - Single';
  const release = {
    'wrapperType': 'collection',
    'collectionType': 'Album',
    'collectionId': 1684632011,
    'collectionName': title,
    'artistName': artist,
    'trackCount': 1,
  };
  const song = {
    'wrapperType': 'track',
    'kind': 'song',
    'trackName': 'ghost boy',
    'trackId': 1684632014,
    'collectionName': title,
    'artistName': artist,
  };
  http.Response results(List<Object> items) =>
      http.Response(jsonEncode({'results': items}), 200);

  test(
    'a missing album search result resolves through the artist collection',
    () async {
      final service = MusicCatalogService.withClient(
        MockClient((request) async {
          final q = request.url.queryParameters;
          if (request.url.path == '/search') {
            if (q['entity'] == 'album') return results([]);
            return results([
              {'artistName': artist, 'artistId': 1077454941},
            ]);
          }
          if (q['id'] == '1077454941') {
            if (q['entity'] == 'album') return results([release]);
            return results([
              {
                ...song,
                'collectionName': "EVERYBODY'S EVERYTHING",
                'trackId': 2,
              },
            ]);
          }
          expect(q['id'], '1684632011');
          return results([release, song]);
        }),
      );
      final tracks = await service.album(artist, title);
      expect(tracks.single.id, '1684632014');
      expect(tracks.single.album, title);
    },
  );

  test(
    'empty lookups retry and distinct collection IDs never share cached songs',
    () async {
      var attempts = 0;
      final service = MusicCatalogService.withClient(
        MockClient((request) async {
          final id = request.url.queryParameters['id'];
          if (id == null) return results([]);
          if (attempts++ == 0) return results([release]);
          return results([
            {...song, 'trackId': int.parse(id) + 3},
          ]);
        }),
      );
      Future<String> lookup(int id) async =>
          (await service.album(artist, title, collectionId: id)).single.id;
      expect(
        await service.album(artist, title, collectionId: 1684632011),
        isEmpty,
      );
      expect(await lookup(1684632011), '1684632014');
      expect(await lookup(100), '103');
      expect(await lookup(1684632011), '1684632014');
      expect(attempts, 3);
    },
  );
}
