import '../models/addon.dart';
import 'library_search.dart';

/// Recognises one song listed by several sources, which often disagree on
/// where guest artists are credited. Remixes, live versions and other named
/// versions stay separate.
class SongIdentity {
  SongIdentity(this.track)
      : _artist = _normalize(track.artist),
        _names = {
          for (final name in track.artist.split(_between))
            _normalize(name.replaceFirst(_topic, '')),
        }..remove('') {
    var guests = '';
    final title = track.title.replaceAll(_label, '').replaceAllMapped(_credit,
        (match) {
      guests = '$guests ${match[1] ?? match[2] ?? ''}';
      return ' ';
    });
    _guests = _normalize(guests).split(' ').toSet()
      ..removeAll(const {'', 'and'});
    base = _normalize(title);
    _title = _normalize(track.title);
  }

  /// Keeps every script, so Japanese or Cyrillic titles can be told apart.
  static String _normalize(String text) =>
      LibrarySearch.normalize(text.replaceAll(RegExp("['’‘]"), ''));

  static final _between = RegExp(
      r'\s*[,;&/]\s*|\s+(?:feat\.?|ft\.?|featuring|with|and|x)\s+',
      caseSensitive: false);
  static final _topic = RegExp(r'\s+-\s+Topic$', caseSensitive: false);
  static final _label = RegExp(
      r'[(\[](?:explicit|clean|official (?:music |lyric )?(?:video|audio))[)\]]',
      caseSensitive: false);

  /// "(feat. A & B)", or "feat. A & B" up to a bracket or a " - ".
  static final _credit = RegExp(
      r'[(\[]\s*(?:feat\.?|ft\.?|featuring|with)\s+([^)\]]*)[)\]]'
      r'|\s(?:feat\.?|ft\.?|featuring)\s((?:(?!\s[-–]\s)[^(\[])*)',
      caseSensitive: false);

  final TrackResult track;
  final String _artist;
  final Set<String> _names;
  late final Set<String> _guests;
  late final String _title;

  /// The title without credits. Only songs that share it can be the same.
  late final String base;

  bool matches(SongIdentity other) {
    if (base.isEmpty || _artist.isEmpty || base != other.base) return false;
    if (_title == other._title && _artist == other._artist) return true;
    if (_names.intersection(other._names).isEmpty) return false;
    // "Song (feat. A)" and "Song (feat. B)" are different recordings.
    if (_guests.isNotEmpty && other._guests.isNotEmpty &&
        _guests.intersection(other._guests).isEmpty) {
      return false;
    }
    final a = track.duration, b = other.track.duration;
    return a == null || b == null || (a - b).abs() <= 5;
  }
}
