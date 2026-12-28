class AddonManifest {
  final String id;
  final String name;
  final String version;
  final String? description;
  final List<String> resources;
  final List<String> types;

  const AddonManifest({
    required this.id,
    required this.name,
    required this.version,
    this.description,
    this.resources = const [],
    this.types = const [],
  });

  bool get canSearch => resources.contains('search');
  bool get canStream => resources.contains('stream');

  factory AddonManifest.fromJson(Map<String, dynamic> json) {
    return AddonManifest(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown',
      version: json['version'] as String? ?? '0',
      description: json['description'] as String?,
      resources: (json['resources'] as List?)?.cast<String>() ?? const [],
      types: (json['types'] as List?)?.cast<String>() ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        if (description != null) 'description': description,
        'resources': resources,
        'types': types,
      };
}

class InstalledAddon {
  final String baseUrl;
  final AddonManifest manifest;

  const InstalledAddon({required this.baseUrl, required this.manifest});

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'manifest': manifest.toJson(),
      };

  factory InstalledAddon.fromJson(Map<String, dynamic> json) {
    return InstalledAddon(
      baseUrl: json['baseUrl'] as String,
      manifest: AddonManifest.fromJson(
        Map<String, dynamic>.from(json['manifest'] as Map),
      ),
    );
  }
}

/// The music service an add-on's song comes from, as far as its data says.
/// One add-on can serve several, so its own name does not tell.
String? musicServiceOf(Map<String, dynamic> json) {
  for (final key in const ['source', 'provider', 'service', 'platform']) {
    final service = _knownService(json[key]);
    if (service != null) return service;
  }
  // A video ID means the audio is YouTube's even when Spotify describes it.
  final video = json['videoId'];
  if (video is String && video.trim().isNotEmpty) return 'YouTube';
  for (final key in const ['id', 'url', 'URL', 'externalUrl', 'shareUrl']) {
    final value = json[key];
    if (value is! String) continue;
    final uri = Uri.tryParse(value.trim());
    // Links, and IDs such as spotify:track:… or youtube:….
    final service = uri == null || uri.scheme.isEmpty ? null
        : _knownService(uri.host.isEmpty ? uri.scheme : _site(uri.host));
    if (service != null) return service;
  }
  final spotify = json['spotifyTrackId'];
  return spotify is String && spotify.trim().isNotEmpty ? 'Spotify' : null;
}

String _site(String host) {
  final parts = host.toLowerCase().split('.');
  return parts.length < 2 ? host : parts[parts.length - 2];
}

String? _knownService(Object? value) => value is! String ? null
    : switch (value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')) {
        'youtube' || 'youtubemusic' || 'ytmusic' || 'yt' || 'ytm' || 'youtu' =>
          'YouTube',
        'spotify' => 'Spotify',
        'soundcloud' => 'SoundCloud',
        'tidal' => 'TIDAL',
        'deezer' => 'Deezer',
        'qobuz' => 'Qobuz',
        'bandcamp' => 'Bandcamp',
        'applemusic' => 'Apple Music',
        _ => null,
      };

class TrackResult {
  final String id;
  final String title;
  final String artist;
  final String? album;
  final int? duration;
  final String? artworkUrl;
  final String? format;
  final String? isrc;
  final List<String> genres;
  /// Direct playable URL when the search source already provides one (e.g. iTunes preview).
  final String? previewUrl;
  /// Public catalog URL, never an addon stream or private playback URL.
  final String? shareUrl;
  /// Spotify track ID (22 base62 chars) for services like Spicy Lyrics.
  final String? spotifyTrackId;
  /// YouTube video ID from stream-capable addons (used for direct Spicy Lyrics lookup).
  final String? videoId;
  final String sourceId;
  final String sourceName;
  /// The service behind an add-on's song, such as Spotify or YouTube.
  final String? service;
  /// Where this song is from, in words for the listener.
  String get sourceLabel => service ?? sourceName.trim();
  /// True when this hit came from a stream-capable addon with a resolvable id.
  final bool fromStreamAddon;
  final String? addonBaseUrl;

  const TrackResult({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.duration,
    this.artworkUrl,
    this.format,
    this.isrc,
    this.genres = const [],
    this.previewUrl,
    this.shareUrl,
    this.spotifyTrackId,
    this.videoId,
    required this.sourceId,
    required this.sourceName,
    this.service,
    this.fromStreamAddon = false,
    this.addonBaseUrl,
  });

  /// Key used to collapse duplicate songs across sources.
  String get dedupeKey {
    if (isrc != null && isrc!.isNotEmpty) {
      return 'isrc:${isrc!.toUpperCase()}';
    }
    return 't:${_norm(title)}|a:${_norm(artist)}';
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  factory TrackResult.fromAddonJson(
    Map<String, dynamic> json, {
    required String addonBaseUrl,
    required String addonName,
    required bool canStream,
  }) {
    // Extract Spotify track ID from addon response
    String? spotifyTrackId;
    
    // Try explicit field first
    if (json.containsKey('spotifyTrackId')) {
      spotifyTrackId = json['spotifyTrackId'] as String? ?? '';
    }
    
    // Try to extract from URL fields if not explicitly provided
    if (spotifyTrackId == null || spotifyTrackId.isEmpty) {
      final urlField = json['url'] as String? ?? json['URL'] as String? ?? json['streamUrl'] as String?;
      if (urlField != null && urlField.contains('open.spotify.com/track/')) {
        final match = RegExp(r'/track/([a-zA-Z0-9_-]+)').firstMatch(urlField);
        if (match != null) {
          spotifyTrackId = match.group(1)!;
        }
      }
    }

    return TrackResult(
      id: '${json['id']}',
      title: json['title'] as String? ?? 'Unknown',
      artist: json['artist'] as String? ?? 'Unknown',
      album: json['album'] as String?,
      duration: json['duration'] is int ? json['duration'] as int : null,
      artworkUrl: json['artworkURL'] as String?,
      format: json['format'] as String?,
      isrc: json['isrc'] as String?,
      genres: json['genres'] is List
          ? (json['genres'] as List).whereType<String>().toList()
          : json['genre'] is String ? [json['genre'] as String] : const [],
      previewUrl: json['streamURL'] as String?,
      shareUrl: json['shareUrl'] as String? ??
          json['externalUrl'] as String?,
      spotifyTrackId: (spotifyTrackId ?? '').isEmpty ? null : spotifyTrackId,
      videoId: json['videoId'] as String?,
      sourceId: addonBaseUrl,
      sourceName: addonName,
      service: musicServiceOf(json),
      fromStreamAddon: canStream,
      addonBaseUrl: canStream ? addonBaseUrl : null,
    );
  }
}

class StreamInfo {
  final String url;
  final String? format;
  final String? quality;
  final String? via;
  final String? codec;
  final int? bitDepth;
  final int? sampleRate;
  /// The YouTube video this audio belongs to, when the add-on names one.
  final String? videoId;
  /// The music service behind the add-on, when it says so.
  final String? service;

  const StreamInfo({
    required this.url,
    this.format,
    this.quality,
    this.via,
    this.codec,
    this.bitDepth,
    this.sampleRate,
    this.videoId,
    this.service,
  });

  factory StreamInfo.fromJson(Map<String, dynamic> json,
      {String? via, String? videoId, String? service}) {
    return StreamInfo(
      url: json['url'] as String,
      format: json['format'] as String?,
      quality: json['quality'] as String?,
      via: via,
      codec: json['codec'] is String ? json['codec'] as String : null,
      bitDepth: _wholeNumber(json['bitDepth'] ?? json['bit_depth'], 1, 64),
      sampleRate: _wholeNumber(json['sampleRate'] ?? json['sample_rate'], 1000, 768000),
      videoId: json['videoId'] is String ? json['videoId'] as String : videoId,
      service: _knownService(json['source'] ?? json['provider']) ?? service,
    );
  }

  static int? _wholeNumber(Object? value, int min, int max) {
    final number = value is num ? value : int.tryParse('$value');
    if (number == null || !number.isFinite || number < min || number > max || number != number.round()) return null;
    return number.toInt();
  }
}
