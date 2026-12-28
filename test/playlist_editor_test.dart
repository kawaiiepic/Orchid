import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/widgets/playlist_editor.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

void main() {
  const first = SavedSong('Zebra', 'A');
  const second = SavedSong('Apple', 'B');
  const third = SavedSong('River', 'C');

  test(
      'playlist edits publish one ordered snapshot without changing library membership',
      () async {
    final library = MusicLibrary();
    addTearDown(library.dispose);
    final playlist =
        await library.importPlaylist('Test', [first, second, third]);
    final original = [...library.librarySongs];
    var updates = 0;
    library.addListener(() => updates++);
    await library.editPlaylist(playlist, '  Road trip ', [third, first, first]);
    expect(updates, 1);
    expect(playlist.name, 'Road trip');
    expect(playlist.songs, [third, first]);
    expect(MusicPlaylist.fromJson(playlist.toJson()).songs.map((s) => s.key),
        [third.key, first.key]);
    expect(library.librarySongs, original);
    await expectLater(
        library.editPlaylist(playlist, ' ', []), throwsArgumentError);
    await expectLater(
        library.editPlaylist(
            library.playlists
                .firstWhere((p) => p.id == MusicLibrary.libraryPlaylistId),
            'Bad',
            []),
        throwsStateError);
    await library.deletePlaylist(playlist);
    await expectLater(
        library.editPlaylist(playlist, 'Deleted', []), throwsStateError);
  });

  testWidgets(
      'edit order, add and remove without mutating original before save',
      (tester) async {
    final playlist =
        MusicPlaylist(id: 'p', name: 'Mix', songs: [first, second]);
    PlaylistDraft? draft;
    await tester.pumpWidget(ShadcnApp(
        home: Builder(
            builder: (context) => GestureDetector(
                  onTap: () async {
                    draft = await showPlaylistEditor(
                        context, playlist, [first, second, third]);
                  },
                  child: const Text('Edit'),
                ))));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
        tester.getCenter(find.byIcon(CupertinoIcons.line_horizontal_3).first));
    await drag.moveBy(const Offset(0, 10));
    await tester.pump();
    await drag.moveBy(const Offset(0, 44));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Apple')).dy,
        lessThan(tester.getTopLeft(find.text('Zebra')).dy));
    await tester.tap(find.text('Add songs'));
    await tester.pumpAndSettle();
    expect(find.text('Apple'), findsNothing);
    await tester.tap(find.text('River'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.minus_circle_fill).at(1));
    await tester.pumpAndSettle();
    expect(playlist.songs, [first, second]);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(draft?.songs, [second, third]);
  });
}
