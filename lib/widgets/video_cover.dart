import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../services/orchid_audio_player.dart';
import '../services/youtube_link.dart';

/// A song's YouTube video in place of its cover: silent, looping and following
/// the song, like animated album artwork. [fallback] shows until it plays.
class VideoCover extends StatefulWidget {
  const VideoCover({
    super.key,
    required this.videoId,
    required this.player,
    required this.fallback,
    this.onFailure,
  });

  /// Must be an ID that [YouTubeLink.validId] accepts.
  final String videoId;
  final OrchidAudioPlayer player;
  final Widget fallback;
  final VoidCallback? onFailure;

  static bool get supported => WebViewPlatform.instance != null;

  /// YouTube refuses players that do not say which app they are in.
  static const _app = 'https://dev.blossomvale.orchid';

  /// [play] and [follow] are called from Dart. A video is only moved when it
  /// has drifted, because every jump makes it buffer.
  static String page(String id) => '''
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
html,body{margin:0;height:100%;overflow:hidden;background:#000}
iframe{position:absolute;top:50%;left:50%;width:178vh;height:100vh;
min-width:100vw;transform:translate(-50%,-50%);border:0}
</style></head><body><div id="v"></div><script>
var p,ready=false,want=false,at=0,since=0;
function say(m){Orchid.postMessage(m)}
function apply(){
  if(!ready)return;
  if(!want){p.pauseVideo();return}
  var d=p.getDuration();
  if(d>0){
    var to=(at+(Date.now()-since)/1000)%d,gap=Math.abs(p.getCurrentTime()-to);
    if(Math.min(gap,d-gap)>2)p.seekTo(to,true);
  }
  if(p.getPlayerState()!==1)p.playVideo();
}
function follow(seconds,playing){
  at=seconds;since=Date.now();want=playing;apply();
}
function onYouTubeIframeAPIReady(){
  p=new YT.Player('v',{videoId:'$id',
    playerVars:{autoplay:1,mute:1,controls:0,playsinline:1,loop:1,
      playlist:'$id',disablekb:1,fs:0,rel:0,iv_load_policy:3,origin:'$_app',
      widget_referrer:'$_app'},
    events:{
      onReady:function(){p.mute();ready=true;apply();say('ready')},
      onStateChange:function(e){
        if(e.data===1){say('playing');apply()}},
      onError:function(){say('error')}}});
}
</script><script src="https://www.youtube.com/iframe_api" onerror="say('error')"></script>
</body></html>''';

  @override
  State<VideoCover> createState() => _VideoCoverState();
}

class _VideoCoverState extends State<VideoCover> with WidgetsBindingObserver {
  late final WebViewController _web;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timeout;
  bool _loaded = false;
  bool _shown = false;
  bool _failed = false;
  bool _onScreen = true;
  bool _foreground = true;
  bool? _sentPlaying;
  Duration _sentPosition = Duration.zero;
  final _sinceSent = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _web = WebViewController.fromPlatformCreationParams(
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true,
              mediaTypesRequiringUserAction: const {})
          : const PlatformWebViewControllerCreationParams(),
    );
    _subscriptions
      ..add(widget.player.progressStream.listen((_) => _follow()))
      ..add(widget.player.playerStateStream.listen((_) => _follow()));
    unawaited(_start());
  }

  Future<void> _start() async {
    _timeout = Timer(const Duration(seconds: 20), _fail);
    try {
      final platform = _web.platform;
      if (platform is AndroidWebViewController) {
        await platform.setMediaPlaybackRequiresUserGesture(false);
      }
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.addJavaScriptChannel('Orchid', onMessageReceived: _heard);
      await _web.setNavigationDelegate(NavigationDelegate(
        // The page itself never leaves; only the player inside it loads.
        onNavigationRequest: (request) => !request.isMainFrame ||
                request.url == 'about:blank' ||
                request.url.startsWith(VideoCover._app)
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ));
      await _web.loadHtmlString(VideoCover.page(widget.videoId),
          baseUrl: VideoCover._app);
    } catch (error) {
      debugPrint('[Orchid Artwork] Video cover unavailable: $error');
      _fail();
    }
  }

  void _heard(JavaScriptMessage message) {
    if (!mounted || _failed) return;
    switch (message.message) {
      case 'ready':
        _loaded = true;
        _timeout?.cancel();
        _follow();
      case 'playing':
        if (!_shown) setState(() => _shown = true);
      case 'error':
        _fail();
    }
  }

  void _fail() {
    if (!mounted || _failed) return;
    _timeout?.cancel();
    setState(() {
      _failed = true;
      _shown = false;
    });
    widget.onFailure?.call();
  }

  /// Tell the page about play, pause and seeks, and correct drift now and then.
  void _follow() {
    if (!mounted || !_loaded || _failed) return;
    final playing = widget.player.playing && _onScreen && _foreground;
    final position = widget.player.position;
    final expected = _sentPosition +
        (_sentPlaying == true ? _sinceSent.elapsed : Duration.zero);
    if (playing == _sentPlaying &&
        (!playing || _sinceSent.elapsed < const Duration(seconds: 10)) &&
        (position - expected).abs() < const Duration(seconds: 1)) {
      return;
    }
    _sentPlaying = playing;
    _sentPosition = position;
    _sinceSent
      ..reset()
      ..start();
    _web
        .runJavaScript('follow(${position.inMilliseconds / 1000},$playing)')
        .ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = TickerMode.valuesOf(context).enabled;
    _follow();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _follow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _web.loadRequest(Uri.parse('about:blank')).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        // Taps and swipes belong to the player underneath, as on a cover.
        if (!_failed)
          IgnorePointer(child: WebViewWidget(controller: _web)),
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: _shown ? 0 : 1,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeInOut,
            child: widget.fallback,
          ),
        ),
      ]);
}
