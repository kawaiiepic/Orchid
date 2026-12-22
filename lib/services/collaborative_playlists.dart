import 'music_library.dart';
import 'orchid_account.dart';

/// Shared collections are revisioned independently of the personal library.
class SharedPlaylist {
  final MusicPlaylist playlist;
  final int revision;
  final bool owner;
  final int members;

  SharedPlaylist.fromJson(Map<String, dynamic> data)
      : playlist = MusicPlaylist.fromJson(data),
        revision = data['revision'] as int,
        owner = data['owner'] == true,
        members = data['members'] as int;
  String get id => playlist.id;
  String get path => '/${Uri.encodeComponent(id)}';
}

class CollaborativePlaylistService {
  final OrchidAccount account;
  CollaborativePlaylistService(this.account);

  Future<List<SharedPlaylist>> list() async {
    final response = await account.collabGet('');
    return (response['playlists'] as List)
        .map((value) => SharedPlaylist.fromJson(value as Map<String, dynamic>))
        .toList();
  }

  Future<SharedPlaylist> save(String name, List<SavedSong> songs,
      {SharedPlaylist? existing}) async {
    final body = {
      'name': name.trim(),
      'songs': songs.map((song) => song.toJson()).toList(),
      if (existing != null) 'revision': existing.revision,
    };
    final result = existing == null
        ? await account.collabPost('', body)
        : await account.collabPut(existing.path, body);
    return SharedPlaylist.fromJson(result['playlist'] as Map<String, dynamic>);
  }

  Future<SharedPlaylist> join(String code) async {
    final result = await account.collabPost('/join', {'code': code.trim()});
    return SharedPlaylist.fromJson(result['playlist'] as Map<String, dynamic>);
  }

  Future<String> invite(SharedPlaylist item) async {
    final result = await account.collabPost('${item.path}/invite', {});
    return result['code'] as String;
  }

  Future<void> leave(SharedPlaylist item) async {
    await account.collabPost('${item.path}/leave', {});
  }
}
