import '../models/addon.dart';
import 'music_library.dart';

typedef SearchAlbum = ({int? id, String title, String artist, String? artwork});

/// Searches saved metadata without depending on a catalog connection.
class LibrarySearch {
  final tracks = <TrackResult>[];
  final albums = <SearchAlbum>[];
  final artists = <String>[];
  final playlists = <MusicPlaylist>[];

  static final _separator = RegExp(r'[^\p{L}\p{M}\p{N}\p{S}]+', unicode: true);

  static String normalize(String value) =>
      value.toLowerCase().replaceAll(_separator, ' ').trim();

  LibrarySearch(MusicLibrary library, String raw,
      {Iterable<SavedSong> downloads = const []}) {
    final query = normalize(raw);
    if (query.isEmpty) return;
    final words = query.split(' ');
    bool matches(String value) => words.every(value.contains);

    final seenArtists = <String>{};
    void addArtist(String name) {
      final key = normalize(name);
      if (matches(key) && seenArtists.add(key)) artists.add(name);
    }

    library.savedArtists.keys.forEach(addArtist);
    final seenSongs = <(String, String)>{};
    final seenAlbums = <(String, String)>{};
    final lists = library.visiblePlaylists;
    // A track can remain in a playlist after removal from the Songs view.
    for (final song in library.librarySongs
        .followedBy(downloads)
        .followedBy(library.favorites)
        .followedBy(lists.expand((list) => list.songs))) {
      final release = (song.album ?? '').trim().toLowerCase();
      if (!seenSongs.add((song.key, release))) continue;
      final artist = normalize(song.artist);
      final album = normalize(song.album ?? '');
      addArtist(song.artist);
      if (album.isNotEmpty &&
          matches('$artist $album') &&
          seenAlbums.add((artist, album))) {
        albums.add((
          id: null,
          title: song.album!,
          artist: song.artist,
          artwork: song.artwork,
        ));
      }
      if (matches('${normalize(song.title)} $artist $album')) {
        tracks.add(TrackResult(
          id: '${song.key}|$release',
          title: song.title,
          artist: song.artist,
          album: song.album,
          artworkUrl: song.artwork,
          duration: song.duration,
          sourceId: 'orchid-library',
          sourceName: 'Library',
        ));
      }
    }
    playlists.addAll(lists.where((p) => matches(normalize(p.name))));
    playlists
        .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
}
