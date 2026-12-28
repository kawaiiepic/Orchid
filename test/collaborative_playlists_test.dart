import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/screens/collaborative_playlists.dart';
import 'package:orchid/services/collaborative_playlists.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

class _Account extends OrchidAccount {
  @override
  bool get signedIn => true;
  int reads = 0;
  String? lastPath;
  Map<String, dynamic>? lastBody;
  bool conflict = false;
  Map<String, dynamic> data = {
    'id': 'one',
    'name': 'Shared mix',
    'revision': 5,
    'owner': true,
    'members': 2,
    'songs': [
      const SavedSong('Morning', 'A').toJson(),
      const SavedSong('Evening', 'B').toJson(),
    ],
  };
  @override
  Future<Map<String, dynamic>> collabGet(String path) async {
    reads++;
    return {
      'playlists': [data]
    };
  }

  @override
  Future<Map<String, dynamic>> collabPost(
      String path, Map<String, dynamic> body) async {
    lastPath = path;
    lastBody = body;
    if (path == '/one/invite') return {'code': 'orchid'};
    if (path == '/one/leave') return {'success': true};
    return {
      'playlist': {...data, ...body}
    };
  }

  @override
  Future<Map<String, dynamic>> collabPut(
      String path, Map<String, dynamic> body) async {
    lastPath = path;
    lastBody = body;
    if (conflict) {
      data = {...data, 'name': 'Other member edit', 'revision': 6};
      throw const OrchidAuthException(409, 'Conflict');
    }
    return {
      'playlist': {...data, ...body, 'revision': 6}
    };
  }
}

void main() {
  test(
      'shared edits carry server revision, create and join use separate endpoints',
      () async {
    final account = _Account();
    addTearDown(account.dispose);
    final service = CollaborativePlaylistService(account);
    final current = (await service.list()).single;
    final saved = await service.save(
        ' Updated ', current.playlist.songs.reversed.toList(),
        existing: current);
    expect(account.lastBody?['revision'], 5);
    expect(account.lastPath, '/one');
    expect(saved.revision, 6);
    expect(saved.playlist.name, 'Updated');
    expect(saved.playlist.songs.first.title, 'Evening');
    await service.save('Copy', current.playlist.songs);
    expect(account.lastPath, '');
    expect(account.lastBody?.keys, unorderedEquals(['name', 'songs']));
    await service.join(' abc ');
    expect(account.lastPath, '/join');
    expect(account.lastBody, {'code': 'abc'});
    expect(await service.invite(current), 'orchid');
    await service.leave(current);
    expect(account.lastPath, '/one/leave');
  });

  testWidgets('play from selected row and reload on a concurrent edit',
      (tester) async {
    final account = _Account()..conflict = true;
    final library = MusicLibrary();
    addTearDown(account.dispose);
    addTearDown(library.dispose);
    String? song;
    await tester.pumpWidget(ShadcnApp(
        home: CollaborativePlaylists(
            account: account,
            library: library,
            play: (songs, index) => song = songs[index].title)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared mix'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evening'));
    expect(song, 'Evening');
    await tester.tap(find.bySemanticsLabel('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Another member edited'), findsOneWidget);
    expect(find.text('Other member edit'), findsOneWidget);
    expect(account.reads, 2);
    expect(library.playlists, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(account.reads, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 16));
    expect(account.reads, 3);
  });
}
