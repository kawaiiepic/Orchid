import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/same_song.dart';

TrackResult _song(String title, String artist, [int? duration]) => TrackResult(
    id: title, title: title, artist: artist, duration: duration,
    sourceId: 'x', sourceName: 'X');

void main() {
  void check(bool same, TrackResult a, TrackResult b) {
    expect(SongIdentity(a).matches(SongIdentity(b)), same,
        reason: '${a.title} / ${b.title}');
    expect(SongIdentity(b).matches(SongIdentity(a)), same);
  }

  test('one song credited in different ways is the same', () {
    check(true, _song('cryin too much', 'sadeyes', 151),
        _song('Cryin Too Much (feat. Koi & LiL Xtra)', 'sadeyes', 152));
    check(true, _song('TOO MUCH', 'The Kid LAROI, Jung Kook, Central Cee'),
        _song('Too Much', 'The Kid LAROI & Central Cee'));
    check(true, _song('Song ft. Jay-Z', 'Rose'), _song('Song', 'Rose - Topic'));
    check(true, _song('Song (Explicit)', 'Rose'), _song('Song', 'Rose'));
    check(true, _song('愛', '米津'), _song('愛', '米津'));
  });

  test('different songs and versions stay apart', () {
    check(false, _song('Too Much', 'Cryogeyser'), _song('Too Much', 'girl in red'));
    check(false, _song('Song', 'Rose'), _song('Song (Live)', 'Rose'));
    check(false, _song('Song', 'Rose'), _song('Song feat. Ann - Remix', 'Rose'));
    check(false, _song('Song', 'Rose'), _song('Song (feat. Ann) [Remix]', 'Rose'));
    check(false, _song('Song (feat. Ann)', 'Rose'), _song('Song (feat. Bo)', 'Rose'));
    check(false, _song('Song', 'Rose', 180), _song('Song (feat. Ann)', 'Rose', 240));
    check(false, _song('愛 a', '米津'), _song('恋 a', '米津'));
  });
}
