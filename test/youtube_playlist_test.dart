import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/youtube_playlist.dart';

const link = 'https://www.youtube.com/watch?v=QIuv_XpyHkc&list=PLIuNS8f751ag';

http.Response page(List<Map> rows) {
  final data = {
    'metadata': {
      'playlistMetadataRenderer': {'title': 'Slow songs'}
    },
    'sidebar': {
      'videoOwnerRenderer': {
        'title': {'simpleText': 'Curator'}
      }
    },
    'contents': {
      'sectionListRenderer': {
        'contents': [
          {
            'itemSectionRenderer': {'contents': rows}
          },
          {
            'itemSectionRenderer': {
              'contents': [video('Suggested song')]
            }
          },
        ]
      }
    },
  };
  return http.Response(
      '<script>var ytInitialData = ${jsonEncode(data)};</script>"INNERTUBE_CLIENT_VERSION":"2.0"',
      200,
      headers: {'content-type': 'text/html; charset=utf-8'});
}

Map video(String name) => {
      'playlistVideoRenderer': {
        'videoId': 'QIuv_XpyHkc',
        'title': {'simpleText': name},
        'shortBylineText': {
          'runs': [
            {'text': 'Artist - Topic'}
          ]
        },
        'lengthSeconds': '128',
      },
    };

void main() {
  test('recognizes playlist, music, short and watch links', () {
    for (final url in [
      link,
      'https://music.youtube.com/playlist?list=PLIuNS8f751ag&si=x',
      'https://youtu.be/QIuv_XpyHkc?list=PLIuNS8f751ag'
    ]) {
      expect(YouTubePlaylistService.playlistId(url), 'PLIuNS8f751ag');
    }
    for (final url in [
      'https://youtube.com/watch?v=QIuv_XpyHkc',
      'https://youtube.com.example.org/playlist?list=PL123',
      'https://youtube.com/playlist?list=RDMM'
    ]) {
      expect(
          () => YouTubePlaylistService.playlistId(url), throwsFormatException);
    }
  });

  test('imports both layouts in order without duplicates or recommendations',
      () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'www.youtube.com');
      if (request.method == 'GET') {
        expect(request.url.queryParameters['list'], 'PLIuNS8f751ag');
        return page([
          video('Été'),
          video('[Deleted video]'),
          {
            'continuationItemViewModel': {
              'continuationCommand': {
                'innertubeCommand': {
                  'continuationCommand': {'token': 'next'}
                }
              }
            }
          },
        ]);
      }
      expect(jsonDecode(request.body)['continuation'], 'next');
      return http.Response(
          jsonEncode({
            'appendContinuationItemsAction': {
              'continuationItems': [
                video('Été'),
                {
                  'lockupViewModel': {
                    'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
                    'contentId': 'HWgEBT5WSQo',
                    'metadata': {
                      'lockupMetadataViewModel': {
                        'title': {'content': '9tails - rest'}
                      }
                    },
                    'contentImage': {
                      'thumbnailBadgeViewModel': {'text': '2:32'}
                    },
                  }
                },
              ]
            }
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final result =
        await YouTubePlaylistService(client: client).importPublicPlaylist(link);
    expect(result.name, 'Slow songs');
    expect(result.creator, 'Curator');
    expect(result.songs.map((s) => s.key), ['artist|été', '9tails|rest']);
    expect(result.songs.map((s) => s.duration), [128, 152]);
    expect(result.songs.last.artwork, contains('HWgEBT5WSQo'));
  });

  test(
      'fails on inaccessible, empty or incomplete lists rather than saving a partial import',
      () async {
    for (final response in [
      http.Response('', 403),
      page([]),
      page([
        video('First'),
        {
          'continuationItemRenderer': {
            'continuationCommand': {'token': 'more'}
          }
        }
      ])
    ]) {
      final service = YouTubePlaylistService(
          client: MockClient((request) async =>
              request.method == 'POST' ? http.Response('', 503) : response));
      await expectLater(
          service.importPublicPlaylist(link), throwsFormatException);
    }
  });
}
