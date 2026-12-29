import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'orchid_audio_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/addon.dart';
import 'addon_service.dart';
import 'lyrics_appearance.dart';
import 'lyrics_service.dart';
import 'playback_failure.dart';
import 'youtube_link.dart';
import 'stream_quality.dart';
import 'spatial_audio.dart';
import 'flac_playback_source.dart';

enum OrchidRepeatMode { off, all, one }

class PlayerService extends ChangeNotifier {
  final OrchidAudioPlayer player;
  bool eqEnabled=false;
  bool normalizationEnabled=false;
  static const _spatialKey = 'orchid_spatial_stereo';
  SpatialAudioMode spatialMode = SpatialAudioMode.off;
  int _spatialRevision = 0;

  String get pipelineLabel {
    final effects = [
      if (eqEnabled) 'EQ',
      if (normalizationEnabled) 'Normalized',
      if (spatialMode != SpatialAudioMode.off) 'Spatial stereo (${spatialMode.label})',
      if (crossfadeSeconds > 0) 'Crossfade',
    ];
    return effects.isEmpty ? 'Untouched' : effects.join(' · ');
  }

  Future<void> setSpatialMode(SpatialAudioMode mode) async {
    final revision = ++_spatialRevision;
    await player.setSpatialMode(mode);
    if (_disposed || revision != _spatialRevision) return;
    spatialMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (revision == _spatialRevision) await prefs.setString(_spatialKey, mode.name);
  }

  String eqPreset='Flat';
  List<double> eqBands=List<double>.filled(10,0);
  double crossfadeSeconds=0;
  bool get supportsHardwareEq=>true;
  String? streamUrl;
  int _prefetchRevision=0;
  (String, StreamInfo, FlacPlaybackSource)? _prefetchedStream;
  DateTime _prefetchedAt = DateTime(0);
  FlacPlaybackSource? _activeSource;
  StreamSubscription<String>? _trackTransitionSubscription;

  static const Map<String,List<double>> eqPresets={
    'Flat':[0,0,0,0,0,0,0,0,0,0],
    'Bass Boost':[6,6,5,3,1,0,0,0,0,0],
    'Vocal':[-3,-2,-1,0,1,3,4,3,1,0],
    'Treble Boost':[-2,-1,0,0,0,1,2,4,5,6],
    'Warm':[3,3,2,1,0,0,-1,-2,-2,-2],
    'Bright':[-2,-1,0,0,1,1,2,3,4,4],
    'Rock':[5,4,2,0,-1,-1,2,3,4,4],
    'Pop':[-1,0,1,3,3,2,1,-1,-1,-2],
    'Jazz':[3,2,1,1,-1,-1,0,2,2,3],
    'Classical':[4,3,2,1,0,-1,-1,-2,-2,-2],
    'Custom':[0,0,0,0,0,0,0,0,0,0],
  };

  Future<void> _restoreAudioPipeline() async{
    final revision = _spatialRevision;
    try{
      final prefs=await SharedPreferences.getInstance();
      if(_disposed)return;
      eqPreset=prefs.getString('orchid_eq_preset')??'Flat';
      if(!eqPresets.containsKey(eqPreset))eqPreset='Flat';
      eqEnabled=prefs.getBool('orchid_eq_enabled')??false;
      normalizationEnabled=prefs.getBool('orchid_normalization')??false;
      crossfadeSeconds=(prefs.getDouble('orchid_crossfade_seconds')??0).clamp(0.0,12.0);
      final saved=prefs.getStringList('orchid_eq_custom_bands');
      if(saved!=null&&saved.length==10){
        eqBands=saved.map((v)=>(double.tryParse(v)??0).clamp(-12.0,12.0)).toList();
      }
      final savedMode = SpatialAudioMode.fromPreference(prefs.get(_spatialKey));
      // With default settings, wait for actual playback before allocating
      // a native audio worker or opening the system output device.
      if (!eqEnabled && !normalizationEnabled && crossfadeSeconds == 0 &&
          savedMode == SpatialAudioMode.off) {
        if (revision == _spatialRevision) spatialMode = savedMode;
        notifyListeners();
        return;
      }
      await player.setCrossfade(Duration(milliseconds:(crossfadeSeconds*1000).round()));
      await player.setNormalization(normalizationEnabled);
      await _applyEqPreset();
      if (!_disposed && revision == _spatialRevision) {
        await player.setSpatialMode(savedMode);
        if (revision == _spatialRevision) spatialMode = savedMode;
      }
      if(!_disposed)notifyListeners();
    }catch(e){debugPrint('[Orchid Audio] Could not restore effects: $e');}
  }

  List<double> get activeEqBands=>eqPreset=='Custom'?List.of(eqBands):
    List.of(eqPresets[eqPreset]??eqPresets['Flat']!);

  Future<void> _applyEqPreset() async{
    await player.setEq(eqEnabled?activeEqBands:eqPresets['Flat']!);
  }
  Future<void> setEqPreset(String preset) async{
    if(!eqPresets.containsKey(preset))return;
    eqPreset=preset;
    await _applyEqPreset();
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('orchid_eq_preset',preset);
  }
  Future<void> setEqBand(int index,double db) async{
    if(index<0||index>=10)return;
    if(eqPreset!='Custom')eqBands=activeEqBands;
    eqPreset='Custom';
    eqBands[index]=db.clamp(-12.0,12.0);
    await _applyEqPreset();
    notifyListeners();
    final prefs=await SharedPreferences.getInstance();
    await prefs.setString('orchid_eq_preset','Custom');
    await prefs.setStringList('orchid_eq_custom_bands',eqBands.map((v)=>v.toString()).toList());
  }
  Future<void> setEqEnabled(bool enabled) async{
    eqEnabled=enabled;
    await _applyEqPreset();
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('orchid_eq_enabled',enabled);
  }
  Future<void> setNormalization(bool enabled) async{
    await player.setNormalization(enabled);
    normalizationEnabled=enabled;notifyListeners();
    (await SharedPreferences.getInstance()).setBool('orchid_normalization',enabled);
  }
  Future<void> setCrossfade(double seconds) async{
    final duration=seconds.clamp(0.0,12.0);
    await player.setCrossfade(Duration(milliseconds:(duration*1000).round()));
    crossfadeSeconds=duration;
    notifyListeners();
    (await SharedPreferences.getInstance()).setDouble('orchid_crossfade_seconds',crossfadeSeconds);
  }

  final AddonService addonService;
  final LyricsService lyricsService;
  StreamSubscription<OrchidPlayerState>? _stateSubscription;
  OrchidPlayerState? _lastEngineState;
  bool _autoAdvancing = false;
  bool _disposed = false;
  bool keepPlaying = true;
  bool shuffleEnabled = false;
  Future<List<TrackResult>> Function()? radioNextBatch;
  bool radioLoading = false;
  int _radioToken = 0;
  final Set<String> _radioSeen = {};
  Future<void>? _radioTask;

  void stopRadio() {
    ++_radioToken;
    radioNextBatch = null;
    _radioTask = null;
    radioLoading = false;
    _radioSeen.clear();
    notifyListeners();
  }

  Future<void> startRadio(List<TrackResult> tracks,
      Future<List<TrackResult>> Function() nextBatch) async {
    if (tracks.isEmpty) throw StateError('No tracks available for this station');
    stopRadio();
    radioNextBatch = nextBatch;
    _radioSeen.addAll(tracks.map(_trackIdentity));
    final token = _radioToken;
    try {
      await playTrack(tracks.first, fromQueue: tracks);
    } catch (_) {
      if (!_disposed && token == _radioToken) stopRadio();
      rethrow;
    }
  }

  Future<void> _extendRadio() async {
    final fetch = radioNextBatch;
    if (fetch == null || _disposed) return;
    final existing = _radioTask;
    if (existing != null) {
      await existing;
      return;
    }
    final token = _radioToken;
    radioLoading = true;
    Future<void> run() async {
      try {
        final batch = await fetch();
        if (_disposed || token != _radioToken) return;
        for (final track in batch) {
          if (_radioSeen.add(_trackIdentity(track))) queue.add(track);
        }
      } catch (e) {
        debugPrint('[Orchid Radio] Unable to extend station: $e');
      } finally {
        if (!_disposed && token == _radioToken) {
          radioLoading = false;
          notifyListeners();
        }
      }
    }
    final task = run();
    _radioTask = task;
    notifyListeners();
    await task;
    if (identical(_radioTask, task)) _radioTask = null;
  }

  OrchidRepeatMode repeatMode = OrchidRepeatMode.off;
  final Random _shuffleRandom = Random();
  static const _keepPlayingKey = 'orchid_keep_playing';
  /// Suggested songs, shown separately from the user's actual queue.
  List<TrackResult> recommendations = [];
  bool recommendationsLoading = false;
  Future<void>? _recommendationRequest;
  int _recommendationToken = 0;

  TrackResult? current;
  String? playingVia;
  StreamInfo? _activeStream;
  FlacStreamInfo? _verifiedFlac;
  LyricsResult? lyrics;
  bool lyricsLoading = false;
  bool resolving = false;
  bool _needsLoad = false;
  String? error;

  bool get playbackLoading => resolving || (error == null &&
      (player.processingState == OrchidProcessingState.loading ||
       player.processingState == OrchidProcessingState.buffering));

  static const _lastTrackKey = 'orchid_last_track';

  void clearSession() {
    ++lyricsGeneration;
    ++_prefetchRevision;
    ++_recommendationToken;
    _recommendationRequest = null;
    stopRadio();
    current = null;
    queue = [];
    queueIndex = -1;
    history = [];
    recommendations = [];
    recommendationsLoading = false;
    resolving = false;
    lyricsLoading = false;
    _needsLoad = false;
    lyrics = null;
    playingVia = null;
    streamUrl = null;
    error = null;
    _setStreamQuality(null);
    unawaited(_activeSource?.dispose());
    unawaited(_prefetchedStream?.$3.dispose());
    _activeSource = null;
    _prefetchedStream = null;
    unawaited(player.recoverEngine().then((_) async {
      if (!_disposed) await _restoreAudioPipeline();
    }).catchError((Object e) => debugPrint('Audio reset failed: $e')));
    unawaited(SharedPreferences.getInstance().then((p) async {
      if (current == null) await p.remove(_lastTrackKey);
    }));
    notifyListeners();
  }

  Future<void> _restoreLastTrack() async {
    final generation = lyricsGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastTrackKey);
      if (_disposed || generation != lyricsGeneration || current != null || raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final track = TrackResult(
        id: data['id'] as String,
        title: data['title'] as String,
        artist: data['artist'] as String,
        album: data['album'] as String?,
        artworkUrl: data['artwork'] as String?,
        duration: data['duration'] as int?,
        isrc: data['isrc'] as String?,
        spotifyTrackId: data['spotifyTrackId'] as String?,
        sourceId: data['sourceId'] as String,
        sourceName: data['sourceName'] as String,
      );
      current = track;
      queue = [track];
      queueIndex = 0;
      _needsLoad = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[Orchid] Could not restore last track: $e');
    }
  }

  Future<void> _rememberTrack(TrackResult track) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || current != track) return;
      await prefs.setString(_lastTrackKey, jsonEncode({
        'id': track.id, 'title': track.title, 'artist': track.artist,
        'album': track.album, 'artwork': track.artworkUrl,
        'duration': track.duration, 'isrc': track.isrc,
        'spotifyTrackId': track.spotifyTrackId,
        'sourceId': track.sourceId, 'sourceName': track.sourceName,
      }));
    } catch (e) {
      debugPrint('[Orchid] Could not save last track: $e');
    }
  }

  List<TrackResult> queue = [];
  int queueIndex = -1;
  /// Recent tracks (oldest → newest), excluding the current one.
  List<TrackResult> history = [];
  List<InstalledAddon> _addons = [];

  double volume = 1.0;

  /// Bumps when the loaded track identity changes — drives lyric crossfades.
  int lyricsGeneration = 0;
  StreamSubscription<Duration?>? _durationSubscription;
  int? _lyricsReadyGeneration;
  // The length the current lyrics were chosen for, once the audio's is known.
  int? _lyricsAudioSeconds;
  bool _playingPreview = false;
  int? _manualLyricsGeneration;

  PlayerService({
    required this.addonService,
    LyricsService? lyricsService,
    OrchidAudioPlayer? player,
  })  : lyricsService = lyricsService ?? LyricsService(),
        player = player ?? OrchidAudioPlayer() {
    unawaited(_restoreLastTrack());
    unawaited(_restoreKeepPlaying());
    unawaited(_restoreAudioPipeline());
    _trackTransitionSubscription=this.player.trackTransitions.listen(_handleEngineTransition);
    _durationSubscription = this.player.durationStream.listen((_) {
      if (current != null && !resolving) unawaited(_matchLyricsToAudio());
    });
    _stateSubscription = this.player.playerStateStream.listen((state) {
      if (_disposed) return;
      // One change in the engine arrives as several identical reports.
      final last = _lastEngineState;
      _lastEngineState = state;
      if (last?.playing != state.playing ||
          last?.processingState != state.processingState) {
        notifyListeners();
      }
      if (state.processingState == OrchidProcessingState.completed &&
          !_autoAdvancing && !resolving && error == null &&
          (hasNext || repeatMode == OrchidRepeatMode.one)) {
        _autoAdvancing = true;
        unawaited(_advanceAfterCompletion());
      }
    });
  }

  Future<void> _restoreKeepPlaying() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      keepPlaying = prefs.getBool(_keepPlayingKey) ?? true;
      notifyListeners();
    } catch (e) {
      debugPrint('[Orchid] Keep Playing preference unavailable: $e');
    }
  }

  Future<void> setKeepPlaying(bool enabled) async {
    keepPlaying = enabled;
    if (!enabled) {
      _invalidateRecommendations();
    } else {
      unawaited(prepareRecommendations());
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keepPlayingKey, enabled);
    } catch (e) {
      debugPrint('[Orchid] Could not save Keep Playing preference: $e');
    }
  }

  // The mini player is keyed to current. Give an empty queue a visible,
  // paused selection without resolving a stream until Play is pressed.
  bool _stageFirstTrack(TrackResult track) {
    if (current != null || queue.isNotEmpty) return false;
    current = track;
    queue = [track];
    queueIndex = 0;
    _needsLoad = true;
    notifyListeners();
    return true;
  }

  /// Add a track after all currently queued music, without interrupting audio.
  void addToQueue(TrackResult track) {
    if (_stageFirstTrack(track)) return;
    if (queue.isEmpty && current != null) {
      queue = [current!];
      queueIndex = 0;
    }
    queue.add(track);
    notifyListeners();
    unawaited(_schedulePrefetch());
  }

  /// Insert a track immediately after the current track without
  /// interrupting playback.
  void addNextToQueue(TrackResult track) {
    if (_stageFirstTrack(track)) return;
    if (queue.isEmpty && current != null) {
      queue = [current!];
      queueIndex = 0;
    }
    final nextIndex = (queueIndex + 1).clamp(0, queue.length);
    queue.insert(nextIndex, track);
    _upcomingChanged();
  }

  void removeUpcoming(int index) {
    if (index <= queueIndex || index >= queue.length) return;
    queue.removeAt(index);
    _upcomingChanged();
  }

  /// Both indices refer to the full queue, with [to] the final position.
  void moveUpcoming(int from, int to) {
    if (from == to || from <= queueIndex || to <= queueIndex ||
        from >= queue.length || to >= queue.length) {
      return;
    }
    queue.insert(to, queue.removeAt(from));
    _upcomingChanged();
  }

  /// Forget the songs played this session.
  void clearHistory() {
    history = [];
    notifyListeners();
  }

  void clearUpcoming() {
    if (queueIndex + 1 >= queue.length) return;
    queue.removeRange(queueIndex + 1, queue.length);
    if (radioNextBatch != null) stopRadio();
    _upcomingChanged();
  }

  Future<void> playQueueIndex(int index) async {
    if (index < 0 || index >= queue.length) return;
    if (index != queueIndex) _pushHistory(current);
    queueIndex = index;
    await _loadAndPlay(queue[index]);
  }

  void _upcomingChanged() {
    // Removing a prepared item from Dart alone leaves the native crossfade
    // free to start it even after the listener has cleared the queue.
    final next = hasQueuedNext ? _trackKey(queue[queueIndex + 1]) : null;
    if (next == null || !player.canAdvanceTo(next)) {
      ++_prefetchRevision;
      final stale = _prefetchedStream;
      _prefetchedStream = null;
      unawaited(player.clearPrepared().catchError((Object e) {
        debugPrint('[Orchid Audio] Could not clear prepared track: $e');
      }).whenComplete(() async { await stale?.$3.dispose(); }));
    }
    notifyListeners();
    unawaited(_schedulePrefetch());
  }

  String _trackIdentity(TrackResult t) =>
      '${t.artist.trim().toLowerCase()}|${t.title.trim().toLowerCase()}';

  /// Prefetch suggestions while the current song is playing. The suggestions
  /// remain separate from manually queued tracks until the listener skips or
  /// the existing queue ends.
  Future<void> prepareRecommendations({bool refresh = false}) async {
    if (_disposed || !keepPlaying || current == null || current!.sourceId == 'orchid-download') return;
    final existing = _recommendationRequest;
    if (existing != null) {
      // All callers share the same lookup. A session or song change may
      // invalidate the seed while waiting, so never start a second search.
      await existing;
      return;
    }
    if (!refresh && recommendations.isNotEmpty) return;

    final seed = current!;
    final token = ++_recommendationToken;
    recommendationsLoading = true;
    notifyListeners();

    Future<void> load() async {
      try {
        // Artist is a meaningful starting point and works for both catalog
        // tracks and tracks provided by external addons.
        final found = await addonService.search(_addons, seed.artist)
            .timeout(const Duration(seconds: 22));
        if (_disposed || !keepPlaying || token != _recommendationToken) return;
        final seen = <String>{
          ...queue.map(_trackIdentity),
          ...history.map(_trackIdentity),
          _trackIdentity(seed),
        };
        recommendations = [
          for (final track in found)
            if (track.title.trim().isNotEmpty &&
                track.artist.trim().isNotEmpty &&
                seen.add(_trackIdentity(track))) track,
        ].take(12).toList();
      } catch (e) {
        debugPrint('[Orchid] Keep Playing lookup unavailable: $e');
      } finally {
        if (!_disposed && token == _recommendationToken) {
          recommendationsLoading = false;
          notifyListeners();
        }
      }
    }

    final task = load();
    _recommendationRequest = task;
    try {
      await task;
    } finally {
      if (identical(_recommendationRequest, task)) {
        _recommendationRequest = null;
      }
    }
  }

  Future<bool> _appendRecommendations() async {
    if (_disposed || !keepPlaying || current == null || current!.sourceId == 'orchid-download') return false;
    final generation = lyricsGeneration;
    if (recommendations.isEmpty) await prepareRecommendations(refresh: true);
    if (_disposed || generation != lyricsGeneration || !keepPlaying || recommendations.isEmpty) return false;
    final seen = queue.map(_trackIdentity).toSet();
    final added = <TrackResult>[];
    for (final track in recommendations) {
      if (seen.add(_trackIdentity(track))) added.add(track);
    }
    recommendations = [];
    if (added.isEmpty) return false;
    queue.addAll(added);
    if (shuffleEnabled) _shuffleUpcoming();
    notifyListeners();
    return true;
  }

  Future<void> _advanceAfterCompletion() async {
    try {
      // Let the audio stream finish delivering its last completion event.
      // The guard prevents duplicate advances while the next source resolves.
      if (_disposed || resolving ||
          player.processingState != OrchidProcessingState.completed) {
        return;
      }
      if (repeatMode == OrchidRepeatMode.one && current != null) {
        await player.seek(Duration.zero);
        await player.play();
        return;
      }
      if (!hasQueuedNext && repeatMode == OrchidRepeatMode.all && queue.isNotEmpty) {
        await playNext();
        return;
      }
      if (!hasQueuedNext && radioNextBatch != null) {
        await _extendRadio();
      }
      if (!hasQueuedNext && keepPlaying && radioNextBatch == null) {
        await _appendRecommendations();
      }
      if (_disposed || !hasQueuedNext || resolving ||
          player.processingState != OrchidProcessingState.completed) {
        return;
      }
      await playNext();
    } catch (e) {
      debugPrint('[Orchid] Unable to auto-play next queue track: $e');
    } finally {
      _autoAdvancing = false;
    }
  }

  /// A human-readable playback provider label, never a raw stream URL.
  String get sourceLabel => playingVia ?? 'Now playing';

  /// Source encoding, checked separately from the output mixer and DAC.
  String? get qualityLabel => streamQualityLabel(_activeStream, _verifiedFlac);
  bool get streamQualityVerified => _verifiedFlac != null;

  void _setStreamQuality(StreamInfo? stream) {
    _activeStream = stream;
    _verifiedFlac = stream == null ? null : _activeSource?.info;
  }

  /// The YouTube video that [track] is playing from, if it is.
  String? videoIdFor(TrackResult track) =>
      current?.id == track.id && current?.sourceId == track.sourceId
          ? _activeStream?.videoId : null;

  Future<String?> findVideo(TrackResult track) =>
      addonService.findVideo(track, _addons);

  String _sourceName(String? via, StreamInfo stream, TrackResult track) {
    final name = _providerName(via, stream, track);
    // An add-on can fetch from YouTube under a name of its own.
    final host = Uri.tryParse(stream.url)?.host.toLowerCase() ?? '';
    final service = YouTubeLink.isYouTubeHost(host) ? 'YouTube' : stream.service;
    return service != null &&
            !name.toLowerCase().contains(service.toLowerCase())
        ? '$service · $name' : name;
  }

  String _providerName(String? via, StreamInfo stream, TrackResult track) {
    final raw = (via ?? '').trim();
    if (raw.isEmpty) return track.sourceName.isNotEmpty ? track.sourceName : 'Stream';
    for (final addon in _addons) {
      if (raw == addon.baseUrl || raw.startsWith('${addon.baseUrl}/')) {
        return addon.manifest.name;
      }
    }
    if (raw == track.addonBaseUrl && track.sourceName.isNotEmpty) {
      return track.sourceName;
    }
    if (raw.contains('://') || raw.startsWith('www.')) {
      final uri = Uri.tryParse(raw.startsWith('www.') ? 'https://$raw' : raw);
      final host = (uri?.host ?? '').toLowerCase();
      if (host.contains('youtube') || host == 'youtu.be' ||
          host.contains('googlevideo')) {
        return 'YouTube';
      }
      if (host.contains('spotify')) return 'Spotify';
      if (host.contains('apple.com') || host.contains('itunes')) return 'iTunes';
      return track.sourceName.isNotEmpty ? track.sourceName : 'Stream';
    }
    return raw.length > 32 ? '${raw.substring(0, 32)}…' : raw;
  }

  bool get hasQueuedNext =>
      queueIndex >= 0 && queueIndex < queue.length - 1;
  bool get hasNext =>
      radioNextBatch != null || hasQueuedNext || (repeatMode == OrchidRepeatMode.all && queue.isNotEmpty) ||
      (keepPlaying && current != null && current!.sourceId != 'orchid-download');
  bool get hasPrevious => queueIndex > 0;

  void toggleShuffle() {
    shuffleEnabled = !shuffleEnabled;
    if (shuffleEnabled) _shuffleUpcoming();
    _upcomingChanged();
  }

  /// Apply remote playback options without reshuffling a transferred queue.
  void restoreRemoteOptions({required bool shuffle, required OrchidRepeatMode repeat}) {
    shuffleEnabled=shuffle;
    repeatMode=repeat;
    unawaited(player.setRepeatOne(repeat==OrchidRepeatMode.one));
    notifyListeners();
    unawaited(_schedulePrefetch());
  }

  void cycleRepeatMode() {
    repeatMode = switch (repeatMode) {
      OrchidRepeatMode.off => OrchidRepeatMode.all,
      OrchidRepeatMode.all => OrchidRepeatMode.one,
      OrchidRepeatMode.one => OrchidRepeatMode.off,
    };
    unawaited(player.setRepeatOne(repeatMode==OrchidRepeatMode.one));
    notifyListeners();
    unawaited(_schedulePrefetch());
  }

  void _shuffleUpcoming() {
    final first = queueIndex + 1;
    if (first < 0 || first >= queue.length - 1) return;
    final remaining = queue.sublist(first)..shuffle(_shuffleRandom);
    queue.setRange(first, queue.length, remaining);
  }

  void setAddons(List<InstalledAddon> addons) {
    _addons = addons;
  }

  void _pushHistory(TrackResult? track) {
    if (track == null) return;
    history.removeWhere((t) => _trackIdentity(t) == _trackIdentity(track));
    history.add(track);
    if (history.length > 40) {
      history = history.sublist(history.length - 40);
    }
  }

  Future<void> playTrack(
    TrackResult track, {
    List<TrackResult>? fromQueue,
  }) async {
    if (current != null &&
        !(current!.id == track.id && current!.sourceId == track.sourceId)) {
      _pushHistory(current);
    }

    if (radioNextBatch != null && track.sourceId != 'orchid-radio') stopRadio();
    if (fromQueue != null) {
      queue = List<TrackResult>.from(fromQueue);
      queueIndex = queue.indexWhere(
        (t) => t.id == track.id && t.sourceId == track.sourceId,
      );
      if (queueIndex < 0) {
        queue.insert(0, track);
        queueIndex = 0;
      }
    } else if (queue.isEmpty) {
      queue = [track];
      queueIndex = 0;
    } else {
      final idx = queue.indexWhere(
        (t) => t.id == track.id && t.sourceId == track.sourceId,
      );
      if (idx >= 0) {
        queueIndex = idx;
      } else {
        queue.add(track);
        queueIndex = queue.length - 1;
      }
    }

    if (shuffleEnabled) _shuffleUpcoming();
    await _loadAndPlay(track);
  }

  void _invalidateRecommendations() {
    ++_recommendationToken;
    _recommendationRequest = null;
    recommendations = [];
    recommendationsLoading = false;
  }

  Future<void> _beginNewRecommendations() async {
    _invalidateRecommendations();
    notifyListeners();
    // A full queue needs no speculative artist search on every song.
    if (keepPlaying && queue.length - queueIndex <= 2) {
      await prepareRecommendations();
    }
  }

  Future<void> _loadAndPlay(TrackResult track) async {
    resolving = true;
    playingVia = null;
    _setStreamQuality(null);
    // Choosing the song that is already lined up needs no second lookup, unless
    // its link has had time to expire.
    final lined = _prefetchedStream;
    final ready = lined != null && lined.$1 == _trackKey(track) &&
        DateTime.now().difference(_prefetchedAt) < const Duration(minutes: 10)
        ? lined : null;
    final prepared = ready == null ? lined : null;
    final outgoing = _activeSource;
    _activeSource = null;
    _prefetchedStream = null;
    _invalidateRecommendations();
    ++_prefetchRevision;
    streamUrl=null;
    error = null;
    lyrics = null;
    lyricsLoading = true;
    final generation = ++lyricsGeneration;
    current = track;
    notifyListeners();

    FlacPlaybackSource? pending = ready?.$3;
    // Look the song up while the old one stops.
    final lookup = ready != null
        ? Future.value(ready.$2)
        : addonService
            .resolvePlayback(track, _addons)
            .timeout(const Duration(seconds: 50));
    lookup.ignore();
    try {
      try {
        await player.stopForReplacement().timeout(const Duration(seconds: 2));
      } catch (_) {
        if (_disposed || generation != lyricsGeneration) return;
        await player.recoverEngine();
        if (_disposed || generation != lyricsGeneration) return;
        await _restoreAudioPipeline();
        if (_disposed || generation != lyricsGeneration) return;
        await player.setRepeatOne(repeatMode == OrchidRepeatMode.one);
      } finally {
        unawaited(outgoing?.dispose());
        unawaited(prepared?.$3.dispose());
      }
      if (_disposed || generation != lyricsGeneration) return;
      final stream = await lookup;
      if (_disposed || generation != lyricsGeneration) return;
      playingVia = _sourceName(stream.via ?? stream.quality, stream, track);
      // Start both providers while opening audio. Auto-skip still waits for
      // successful playback and the final provider decision.
      _playingPreview = _isPreview(stream);
      final lyricsRequest = _requestLyrics(track, generation);
      lyricsRequest.ignore(); // The open may fail or be superseded.
      final source = pending ??= await FlacPlaybackSource.prepare(stream,
          cancelled: () => _disposed || generation != lyricsGeneration);
      if (_disposed || generation != lyricsGeneration) return;
      // Volume and play can wait on the same native lock as open. Bound the
      // entire start sequence and detach even if the second attempt stalls.
      Future<void> start() async {
        await player.openTrack(source.location, _trackKey(track));
        if (_disposed || generation != lyricsGeneration) return;
        await player.setVolume(volume);
        if (_disposed || generation != lyricsGeneration) return;
        await player.play();
      }
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          await start().timeout(const Duration(seconds: 12));
          break;
        } on TimeoutException {
          if (_disposed || generation != lyricsGeneration) return;
          await player.recoverEngine();
          if (_disposed || generation != lyricsGeneration) return;
          await player.setCrossfade(Duration(milliseconds: (crossfadeSeconds * 1000).round()));
          await player.setNormalization(normalizationEnabled);
          await player.setSpatialMode(spatialMode);
          await _applyEqPreset();
          await player.setRepeatOne(repeatMode == OrchidRepeatMode.one);
          if (_disposed || generation != lyricsGeneration) return;
          if (attempt == 1) rethrow;
        }
      }
      if (_disposed || generation != lyricsGeneration) return;
      unawaited(_activeSource?.dispose());
      _activeSource = source;
      pending = null;
      streamUrl=stream.url;
      _needsLoad = false;
      unawaited(_rememberTrack(track));
      resolving = false;
      _setStreamQuality(stream);
      notifyListeners();

      unawaited(_schedulePrefetch());
      unawaited(_loadLyricsFor(track, generation, request: lyricsRequest));
      if (radioNextBatch != null) {
        if (queue.length - queueIndex <= 3) unawaited(_extendRadio());
      } else {
        unawaited(_beginNewRecommendations());
      }
    } catch (e, stack) {
      if (_disposed || generation != lyricsGeneration) return;
      final failure = e is PlaybackFailure ? e : playingVia != null
          ? PlaybackFailure.audio(e, source: playingVia)
          : e is TimeoutException
              ? const PlaybackFailure('Looking up the song timed out. Try again.')
              : const PlaybackFailure('Could not find a playable stream. Try again or use another source.');
      _reportPlaybackFailure(failure);
      Error.throwWithStackTrace(failure, stack);
    } finally {
      await pending?.dispose();
    }
  }

  void _reportPlaybackFailure(PlaybackFailure failure) {
    _needsLoad = true;
    resolving = false;
    lyricsLoading = false;
    streamUrl = null;
    _setStreamQuality(null);
    error = failure.message;
    notifyListeners();
  }

  String _trackKey(TrackResult track)=>'${track.sourceId}|${track.id}';

  /// Resolve only the imminent next track. This is essential for seamless
  /// overlap because Eclipse addons return stream URLs asynchronously.
  Future<void> _schedulePrefetch() async{
    if(_disposed||resolving||_needsLoad||!hasQueuedNext||repeatMode==OrchidRepeatMode.one)return;
    final revision=++_prefetchRevision;
    // Let quick skips and queue edits settle before spending a source request.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (_disposed || revision != _prefetchRevision || resolving ||
        !hasQueuedNext || repeatMode == OrchidRepeatMode.one) {
      return;
    }
    final next=queue[queueIndex+1];
    final key=_trackKey(next);
    // The native deck identifies transitions by key. Consecutive copies
    // of the same song must use the normal completion / open path.
    if (player.canAdvanceTo(key) || (current != null && _trackKey(current!) == key)) return;
    FlacPlaybackSource? pending;
    try{
      final result=await addonService.resolvePlayback(next,_addons)
        .timeout(const Duration(seconds:35));
      if(_disposed||revision!=_prefetchRevision||!hasQueuedNext||
        _trackKey(queue[queueIndex+1])!=key) {
        return;
      }
      final source = pending = await FlacPlaybackSource.prepare(result,
          cancelled: () => _disposed || revision != _prefetchRevision);
      if (_disposed || revision != _prefetchRevision) return;
      await player.preloadNext(source.location,key);
      if (!_disposed && revision == _prefetchRevision) {
        unawaited(_prefetchedStream?.$3.dispose());
        _prefetchedStream = (key, result, source);
        _prefetchedAt = DateTime.now();
        pending = null;
      }
    }catch(e){
      debugPrint('[Orchid Audio] Next-track prefetch unavailable: $e');
    } finally {
      await pending?.dispose();
    }
  }

  void _handleEngineTransition(String key){
    if(_disposed||resolving||error!=null||!hasQueuedNext||
        _trackKey(queue[queueIndex+1])!=key) {
      return;
    }
    _pushHistory(current);
    queueIndex++;
    final track=queue[queueIndex];
    current=track;
    _invalidateRecommendations();
    _needsLoad=false;
    error=null;
    unawaited(_rememberTrack(track));
    final preloaded = _prefetchedStream;
    final stream = preloaded?.$1 == key ? preloaded?.$2 : null;
    unawaited(_activeSource?.dispose());
    _activeSource = preloaded?.$3;
    _prefetchedStream = null;
    streamUrl = stream?.url;
    playingVia = stream == null ? track.sourceName : _sourceName(stream.via ?? stream.quality, stream, track);
    lyrics=null;
    lyricsLoading=true;
    final generation=++lyricsGeneration;
    _setStreamQuality(stream);
    notifyListeners();
    _playingPreview = _isPreview(stream);
    unawaited(_loadLyricsFor(track,generation));
    unawaited(_schedulePrefetch());
    if(radioNextBatch!=null&&queue.length-queueIndex<=3){
      unawaited(_extendRadio().then((_)=>
        _schedulePrefetch()));
    }else if(keepPlaying&&queue.length-queueIndex<=2){
      unawaited(_beginNewRecommendations());
    }
  }

  void selectLyrics(LyricsResult result, {required int generation}) {
    if (_disposed || generation != lyricsGeneration || current == null) return;
    _manualLyricsGeneration = generation;
    lyrics = result;
    lyricsLoading = false;
    notifyListeners();
  }

  // A preview is a clip from somewhere inside the song, so no timing fits it.
  bool _isPreview(StreamInfo? stream) =>
      stream?.quality?.toLowerCase() == 'preview';

  /// The catalog length can belong to another version than the source plays.
  /// Once the real length is known, choose lyrics timed for that audio.
  Future<void> _matchLyricsToAudio() async {
    final track = current;
    final audio = player.duration;
    final generation = lyricsGeneration;
    if (_disposed || track == null || audio == null || _playingPreview ||
        generation != _lyricsReadyGeneration ||
        generation == _manualLyricsGeneration) {
      return;
    }
    final seconds = (audio.inMilliseconds / 1000).round();
    final chosenFor = _lyricsAudioSeconds;
    if (seconds <= 0 || (chosenFor == null
        ? LyricsService.sameLength(track, seconds) : chosenFor == seconds)) {
      return;
    }
    _lyricsAudioSeconds = seconds;
    try {
      final result = await _requestLyrics(track, generation, audioSeconds: seconds);
      if (_disposed || generation != lyricsGeneration ||
          generation == _manualLyricsGeneration || _lyricsAudioSeconds != seconds) {
        return;
      }
      lyrics = result ?? lyrics?.untimed;
      notifyListeners();
    } catch (e) {
      debugPrint('[Orchid] Lyrics for this version unavailable: $e');
      if (_disposed || generation != lyricsGeneration ||
          generation == _manualLyricsGeneration) {
        return;
      }
      lyrics = lyrics?.untimed;
      notifyListeners();
    }
  }

  Future<LyricsResult?> _requestLyrics(TrackResult track, int generation,
      {int? audioSeconds}) {
    if (track.sourceId == 'orchid-download' && !addonService.online) {
      return Future.value();
    }
    return lyricsService.fetchFor(track, audioSeconds: audioSeconds,
        timed: !_playingPreview, onSynced: (result) {
      if (_disposed || generation != lyricsGeneration ||
          generation == _manualLyricsGeneration || error != null) {
        return;
      }
      lyrics = result;
      lyricsLoading = false;
      notifyListeners();
    }).timeout(const Duration(seconds: 12));
  }

  Future<void> _loadLyricsFor(TrackResult track, int generation,
      {Future<LyricsResult?>? request}) async {
    try {
      final result = await (request ?? _requestLyrics(track, generation));
      if (_disposed || generation != lyricsGeneration || generation == _manualLyricsGeneration) return;
      lyrics = result;
      lyricsLoading = false;
      _lyricsReadyGeneration = generation;
      _lyricsAudioSeconds = null;
      notifyListeners();
      await _matchLyricsToAudio();
      if (_disposed || generation != lyricsGeneration || generation == _manualLyricsGeneration) return;
      if (playingVia != 'Downloaded' && !_playingPreview &&
          LyricsAppearance.instance.skipUnsynced &&
          lyrics?.hasSync != true && hasNext) {
        await playNext();
      }
    } catch (e) {
      if (_disposed || generation != lyricsGeneration || generation == _manualLyricsGeneration) return;
      debugPrint('[Orchid] Lyrics unavailable: $e');
      lyricsLoading = false;
      notifyListeners();
    }
  }

  Future<void> playNext() async {
    if (!hasQueuedNext && repeatMode == OrchidRepeatMode.all && queue.isNotEmpty) {
      if (shuffleEnabled) queue.shuffle(_shuffleRandom);
      await playQueueIndex(0);
      return;
    }
    final generation = lyricsGeneration;
    if (!hasQueuedNext && radioNextBatch != null) await _extendRadio();
    if (_disposed || generation != lyricsGeneration) return;
    if (!hasQueuedNext && keepPlaying && radioNextBatch == null) {
      await _appendRecommendations();
    }
    if (_disposed || generation != lyricsGeneration || !hasQueuedNext) return;
    if (player.canAdvanceTo(_trackKey(queue[queueIndex+1]))) {
      await player.nextPrepared();
      return;
    }
    if (current != null) _pushHistory(current);
    queueIndex++;
    await _loadAndPlay(queue[queueIndex]);
  }

  Future<void> playPrevious() async {
    if (player.position.inSeconds > 3 || !hasPrevious) {
      await player.seek(Duration.zero);
      return;
    }
    if (current != null) _pushHistory(current);
    queueIndex--;
    await _loadAndPlay(queue[queueIndex]);
  }

  Future<void> togglePlayPause() async {
    if (_disposed || resolving || current == null) return;
    if (_needsLoad) {
      // _loadAndPlay already publishes the detailed failure for this retry.
      try { await _loadAndPlay(current!); } on PlaybackFailure { return; }
      return;
    }
    final generation = lyricsGeneration;
    try {
      if (player.playing) {
        await player.pause();
      } else {
        await player.play();
      }
    } catch (e) {
      if (!_disposed && generation == lyricsGeneration) {
        _reportPlaybackFailure(PlaybackFailure.audio(e, source: playingVia));
      }
      return;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 1.0);
    notifyListeners();
    await player.setVolume(volume);
  }

  Future<void> seek(Duration position) async {
    await player.seek(position);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_radioToken;
    radioNextBatch = null;
    ++_recommendationToken;
    _stateSubscription?.cancel();
    unawaited(_durationSubscription?.cancel());
    _trackTransitionSubscription?.cancel();
    unawaited(player.dispose());
    unawaited(_activeSource?.dispose());
    unawaited(_prefetchedStream?.$3.dispose());
    super.dispose();
  }
}
