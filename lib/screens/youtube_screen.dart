import 'dart:async';

import 'package:flutter/material.dart' as material show MaterialPageRoute;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../models/addon.dart';
import '../services/player_service.dart';
import '../services/song_videos.dart';
import '../services/youtube_link.dart';
import '../widgets/orchid_style.dart';

/// Watch [track] on YouTube. The song pauses for the video and carries on
/// afterwards, unless something else was started in the meantime.
Future<void> openYouTube(
    BuildContext context, PlayerService player, TrackResult track) async {
  final url = YouTubeLink.forTrack(track, videoId: player.videoIdFor(track));
  final navigator = Navigator.of(context, rootNavigator: true);
  final playing = player.current;
  final paused = player.player.playing;
  if (paused) await player.togglePlayPause();
  // Windows and Linux have no web view, so the browser shows the video.
  if (WebViewPlatform.instance == null) {
    await _openOutside(url);
    return;
  }
  if (!navigator.mounted) return;
  await navigator.push(material.MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => YouTubeScreen(
          url: url,
          title: track.title,
          onUseAsCover: (id) async {
            await SongVideos.instance.choose(track, id);
            await SongVideos.instance.setEnabled(true);
          })));
  if (paused && identical(player.current, playing) && !player.player.playing) {
    await player.togglePlayPause();
  }
}

Future<void> _openOutside(Uri url) async {
  try {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (error) {
    debugPrint('[Orchid] Could not open YouTube: $error');
  }
}

/// YouTube's own mobile page, because labels often block embedded players.
class YouTubeScreen extends StatefulWidget {
  const YouTubeScreen({
    super.key,
    required this.url,
    required this.title,
    this.onUseAsCover,
  });

  final Uri url;
  final String title;

  /// Keeps the video on screen as the song's moving cover.
  final Future<void> Function(String videoId)? onUseAsCover;

  @override
  State<YouTubeScreen> createState() => _YouTubeScreenState();
}

class _YouTubeScreenState extends State<YouTubeScreen> {
  late final WebViewController _web;
  bool _loading = true;
  bool _failed = false;
  late String? _video = YouTubeLink.idFromUrl('${widget.url}');

  Future<void> _useAsCover(String id) async {
    await widget.onUseAsCover!(id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _web = WebViewController.fromPlatformCreationParams(
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
              mediaTypesRequiringUserAction: const {})
          : const PlatformWebViewControllerCreationParams(),
    );
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _navigate,
        // YouTube moves between videos without loading a new page.
        onUrlChange: (change) {
          final id = YouTubeLink.idFromUrl(change.url);
          if (mounted && id != _video) setState(() => _video = id);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (mounted && error.isForMainFrame == true) {
            setState(() {
              _loading = false;
              _failed = true;
            });
          }
        },
      ));
      await _web.loadRequest(widget.url);
    } catch (error) {
      debugPrint('[Orchid] YouTube page failed: $error');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  NavigationDecision _navigate(NavigationRequest request) {
    if (!request.isMainFrame) return NavigationDecision.navigate;
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (YouTubeLink.staysInApp(uri) || uri.toString() == 'about:blank') {
      return NavigationDecision.navigate;
    }
    // Ads and links leave for the browser. App links such as youtube://
    // would pull people out of Orchid, so they are ignored.
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      unawaited(_openOutside(uri));
    }
    return NavigationDecision.prevent;
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    unawaited(_start());
  }

  Future<void> _openCurrent() async {
    final shown = Uri.tryParse(await _web.currentUrl() ?? '');
    await _openOutside(
        shown != null && YouTubeLink.staysInApp(shown) ? shown : widget.url);
  }

  @override
  void dispose() {
    // The page can keep playing sound until the web view is collected.
    _web.loadRequest(Uri.parse('about:blank')).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Row(children: [
                OrchidBackButton(onPressed: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(widget.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis)
                        .semiBold()),
                if (widget.onUseAsCover != null && _video != null)
                  OutlineButton(
                    size: ButtonSize.small,
                    onPressed: () => _useAsCover(_video!),
                    child: const Text('Use as cover'),
                  ),
                Semantics(
                  button: true,
                  label: 'Open in YouTube or browser',
                  child: IconButton.ghost(
                    onPressed: _openCurrent,
                    icon: const Icon(LucideIcons.externalLink, size: 20),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: _failed
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Could not load YouTube.'),
                      const SizedBox(height: 12),
                      PrimaryButton(
                          onPressed: _retry, child: const Text('Try again')),
                    ]))
                  : Stack(children: [
                      Positioned.fill(child: WebViewWidget(controller: _web)),
                      if (_loading)
                        const Center(child: OrchidLoadingIndicator()),
                    ]),
            ),
          ]),
        ),
      );
}
