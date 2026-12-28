import '../models/addon.dart';

/// Where to watch a song, and which pages the in-app viewer may open.
abstract final class YouTubeLink {
  static final _id = RegExp(r'^[A-Za-z0-9_-]{11}$');

  static bool isYouTubeHost(String host) => _within(host, 'youtube.com') ||
      _within(host, 'youtu.be') || _within(host, 'googlevideo.com');

  static bool _within(String host, String domain) =>
      host == domain || host.endsWith('.$domain');

  static String? validId(String? value) =>
      value != null && _id.hasMatch(value) ? value : null;

  static String? idFromUrl(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null) return null;
    if (uri.host == 'youtu.be') {
      return validId(uri.pathSegments.firstOrNull);
    }
    return _within(uri.host, 'youtube.com')
        ? validId(uri.queryParameters['v']) : null;
  }

  static String? idFor(TrackResult track, {String? videoId}) =>
      validId(videoId) ?? validId(track.videoId) ?? idFromUrl(track.shareUrl);

  /// The song's own video when one is known, otherwise a search for it.
  /// [videoId] is the video that the song is playing from.
  static Uri forTrack(TrackResult track, {String? videoId}) {
    final id = idFor(track, videoId: videoId);
    return id != null
        ? Uri.https('m.youtube.com', '/watch', {'v': id})
        : Uri.https('m.youtube.com', '/results',
            {'search_query': '${track.artist} ${track.title}'.trim()});
  }

  /// YouTube and Google's consent and sign-in pages stay in the viewer.
  static bool staysInApp(Uri uri) => uri.scheme == 'https' &&
      (_within(uri.host, 'youtube.com') || _within(uri.host, 'youtu.be') ||
          RegExp(r'^(consent|accounts)\.google\.[a-z.]+$').hasMatch(uri.host));
}
