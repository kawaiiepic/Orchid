import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The small subset of Discord IPC required for local Rich Presence.
class DiscordIpc {
  static const _timeout = Duration(seconds: 3);
  static const _maxFrame = 128 * 1024;
  static bool get isAvailable => Platform.isLinux || Platform.isMacOS;

  final Iterable<String>? _paths;
  DiscordIpc({Iterable<String>? paths}) : _paths = paths;

  Socket? _socket;
  final _ready = Completer<void>();
  final _replies = <String, Completer<void>>{};
  Uint8List _buffer = Uint8List(0);
  bool _connected = false, _disposed = false;
  int _nextNonce = 0;
  bool get isConnected => _connected && !_disposed;

  static Iterable<String> _defaultPaths() sync* {
    final env = Platform.environment;
    final runtime = env['XDG_RUNTIME_DIR'];
    final roots = <String>{
      if (runtime != null && runtime.isNotEmpty) ...[
        runtime,
        '$runtime/app/com.discordapp.Discord',
        '$runtime/app/com.discordapp.DiscordCanary',
        '$runtime/app/dev.vencord.Vesktop',
      ],
      for (final key in ['TMPDIR', 'TMP', 'TEMP'])
        if (env[key]?.isNotEmpty == true) env[key]!,
      '/tmp',
    };
    for (final root in roots) {
      for (var i = 0; i < 10; i++) {
        yield '$root/discord-ipc-$i';
      }
    }
  }

  Future<void> initialize(String applicationId) async {
    for (final path in _paths ?? _defaultPaths()) {
      if (_disposed) throw StateError('Discord IPC closed');
      try {
        if (FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
          continue;
        }
        final socket = await Socket.connect(
          InternetAddress(path, type: InternetAddressType.unix),
          0,
          timeout: const Duration(milliseconds: 300),
        );
        if (_disposed) {
          socket.destroy();
          throw StateError('Discord IPC closed');
        }
        _socket = socket;
        break;
      } on SocketException {
        // Try the next local socket (stable, Canary, or a sandbox runtime).
      }
    }
    final socket = _socket;
    if (socket == null) throw StateError('Discord is not running');
    final ready = _ready.future.timeout(_timeout);
    socket.listen(_receive, onError: (Object _) => dispose(), onDone: dispose);
    try {
      _send(0, {'v': 1, 'client_id': applicationId});
      await ready;
    } catch (_) {
      dispose();
      rethrow;
    }
  }

  void _send(int opcode, Object? payload) {
    final data = utf8.encode(jsonEncode(payload));
    final header = ByteData(8)
      ..setUint32(0, opcode, Endian.little)
      ..setUint32(4, data.length, Endian.little);
    _socket!.add([...header.buffer.asUint8List(), ...data]);
  }

  void _receive(Uint8List part) {
    if (_disposed) return;
    _buffer = Uint8List(_buffer.length + part.length)
      ..setAll(0, _buffer)
      ..setAll(_buffer.length, part);
    var offset = 0;
    try {
      while (_buffer.length - offset >= 8) {
        final header = ByteData.sublistView(_buffer, offset, offset + 8);
        final opcode = header.getUint32(0, Endian.little);
        final length = header.getUint32(4, Endian.little);
        if (length > _maxFrame || opcode == 2) {
          dispose();
          return;
        }
        if (_buffer.length - offset < 8 + length) break;
        final end = offset + 8 + length;
        final payload = jsonDecode(
            utf8.decode(Uint8List.sublistView(_buffer, offset + 8, end)));
        offset = end;
        if (opcode == 3) {
          _send(4, payload);
          continue;
        }
        if (opcode != 1 || payload is! Map) continue;
        if (payload['evt'] == 'READY' && !_ready.isCompleted) {
          _connected = true;
          _ready.complete();
        } else if (payload['nonce'] is String) {
          final reply = _replies.remove(payload['nonce']);
          if (payload['evt'] == 'ERROR') {
            reply?.completeError(StateError('Discord rejected the activity'));
          } else {
            reply?.complete();
          }
        }
      }
      if (offset > 0) _buffer = Uint8List.sublistView(_buffer, offset);
    } catch (_) {
      dispose();
    }
  }

  Future<void> setActivity(Map<String, Object?>? activity) async {
    if (!isConnected) throw StateError('Discord IPC is not connected');
    final nonce = (++_nextNonce).toString();
    final reply = Completer<void>();
    _replies[nonce] = reply;
    final response = reply.future.timeout(_timeout);
    try {
      _send(1, {
        'cmd': 'SET_ACTIVITY',
        'args': {'pid': pid, 'activity': activity},
        'nonce': nonce
      });
      await response;
    } finally {
      _replies.remove(nonce);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _connected = false;
    if (_socket != null && !_ready.isCompleted) {
      _ready.completeError(StateError('Discord IPC closed'));
    }
    for (final reply in _replies.values) {
      reply.completeError(StateError('Discord IPC closed'));
    }
    _replies.clear();
    _socket?.destroy();
    _socket = null;
  }
}
