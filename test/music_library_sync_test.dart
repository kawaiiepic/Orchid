import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';

const _first = SavedSong('One', 'Artist');
const _second = SavedSong('Two', 'Artist');
const _third = SavedSong('Three', 'Artist');
const _remote = SavedSong('Remote', 'Artist');
const _queued = SavedSong('Queued', 'Artist');

class _ControlledAccount extends OrchidAccount {
  final retryStarted = Completer<void>();
  final finishRetry = Completer<void>();
  final revisions = <int>[];
  bool failRetry = false;
  int revision = 1;
  Map<String, dynamic> server = {
    'playlists': [
      MusicPlaylist(id: MusicLibrary.libraryPlaylistId, name: 'Library')
          .toJson(),
      MusicPlaylist(id: 'mix', name: 'Mix', songs: [_first, _second, _third])
          .toJson(),
    ],
    'savedArtists': <String, String?>{},
  };

  void remoteEdit() {
    final playlist = (server['playlists'] as List).last as Map;
    (playlist['songs'] as List).add(_remote.toJson());
    (server['savedArtists'] as Map)['Remote artist'] = null;
    revision++;
  }

  @override
  Future<Map<String, dynamic>> loadLibrary() async =>
      {'revision': revision, 'library': server};

  @override
  Future<Map<String, dynamic>> saveLibrary(
      Map<String, dynamic> library, int expected) async {
    revisions.add(expected);
    if (expected != revision) throw const OrchidAuthException(409, 'Conflict');
    if (!retryStarted.isCompleted) {
      retryStarted.complete();
      await finishRetry.future;
      if (failRetry) throw const OrchidAuthException(503, 'Unavailable');
    }
    server = library;
    return {'revision': ++revision};
  }
}

void main() {
  late MusicLibrary library;
  late _ControlledAccount account;
  setUp(() async {
    account = _ControlledAccount();
    library = MusicLibrary()..configure(account);
    await library.setAccount('listener');
    account.remoteEdit();
  });
  tearDown(() {
    library.dispose();
    account.dispose();
  });

  test('queued additions, deletion, reorder and rename survive conflict retry',
      () async {
    final playlist = library.visiblePlaylists.single;
    final firstSave = library.toggleArtistSaved('Local artist');
    await account.retryStarted.future;
    final edit =
        library.editPlaylist(playlist, 'Updated', [_third, _queued, _second]);
    final favorite = library.toggleFavorite(_queued);
    account.finishRetry.complete();
    await Future.wait([firstSave, edit, favorite]);

    expect(account.revisions, [1, 2, 3, 4]);
    void verify() {
      final updated = library.visiblePlaylists.single;
      expect(updated.name, 'Updated');
      expect(updated.songs.map((s) => s.title),
          ['Three', 'Queued', 'Two', 'Remote']);
      expect(library.savedArtists.keys,
          containsAll(['Local artist', 'Remote artist']));
      expect(library.isFavorite(_queued), isTrue);
      expect(library.isInLibrary(_queued), isTrue);
    }

    verify();
    await library.setAccount(null);
    await library.setAccount('listener');
    verify();
  });

  test('failed retry leaves queued writer on unmerged revision', () async {
    account.failRetry = true;
    final first = library.toggleArtistSaved('Local artist');
    final failure = expectLater(first, throwsA(isA<OrchidAuthException>()));
    await account.retryStarted.future;
    final next = library.toggleArtistSaved('Queued artist');
    account.finishRetry.complete();
    await failure;
    await next;
    expect(account.revisions, [1, 2, 1, 2]);
    expect((account.server['savedArtists'] as Map).keys,
        containsAll(['Local artist', 'Remote artist', 'Queued artist']));
    expect(library.visiblePlaylists.single.songs.last.key, _remote.key);
  });
  test('sign out during a retry cannot repopulate a cleared library', () async {
    final first = library.toggleArtistSaved('Local artist');
    await account.retryStarted.future;
    final next = library.toggleFavorite(_queued);
    await library.setAccount(null);
    account.finishRetry.complete();
    await Future.wait([first, next]);
    expect(account.revisions, [1, 2]);
    expect(library.playlists, isEmpty);
    expect(library.savedArtists, isEmpty);
    expect(library.favorites, isEmpty);
  });
}
