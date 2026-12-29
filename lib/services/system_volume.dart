import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The iPhone's own volume, so Orchid's slider and the side buttons agree.
/// [level] stays null elsewhere, where the slider sets Orchid's own volume.
class SystemVolume {
  SystemVolume._();
  static final instance = SystemVolume._();
  static const _channel = MethodChannel('orchid/system_volume');

  final level = ValueNotifier<double?>(null);
  int _watchers = 0;
  Timer? _settling;

  /// While a volume slider is on screen. iOS hides its own volume overlay
  /// for as long as something is watching.
  void watch() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    if (++_watchers > 1) return;
    _channel.setMethodCallHandler((call) async {
      // A drag is ahead of the phone's reports of it.
      if (call.method == 'changed' && _settling == null) {
        level.value = (call.arguments as num).toDouble();
      }
    });
    unawaited(_read('watch'));
  }

  void unwatch() {
    if (_watchers == 0 || --_watchers > 0) return;
    _settling?.cancel();
    _settling = null;
    unawaited(_channel.invokeMethod<void>('unwatch').catchError((Object _) {}));
  }

  Future<void> set(double value) async {
    level.value = value.clamp(0.0, 1.0);
    _settling?.cancel();
    _settling = Timer(const Duration(milliseconds: 400), () {
      _settling = null;
      unawaited(_read('get'));
    });
    try {
      await _channel.invokeMethod<void>('set', level.value);
    } catch (error) {
      debugPrint('[Orchid] Could not set the phone volume: $error');
    }
  }

  Future<void> _read(String method) async {
    try {
      final value = await _channel.invokeMethod<double>(method);
      if (_settling == null && value != null) level.value = value;
    } catch (_) {
      // Without the native side the slider falls back to Orchid's volume.
    }
  }
}
