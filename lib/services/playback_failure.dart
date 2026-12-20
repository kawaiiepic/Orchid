import 'dart:async';

import 'package:http/http.dart' as http;

/// A listener-facing error. Never include server bodies, URLs or credentials.
class PlaybackFailure implements Exception {
  final String message;
  const PlaybackFailure(this.message);

  factory PlaybackFailure.source(String name, Object cause) {
    if (cause is AddonRequestFailure) {
      final status = cause.status;
      if (status == 401 || status == 403) {
        return PlaybackFailure(
          '$name denied the ${cause.operation} request (HTTP $status). '
          'Check the add-on setup or try another source.',
        );
      }
      if (status == 404 || status == 410) {
        return PlaybackFailure(
          '$name no longer offers this ${cause.operation} (HTTP $status). '
          'Try another source.',
        );
      }
      if (status == 429) {
        final wait = cause.retryAfter;
        final seconds = wait == null ? 0 : (wait.inMilliseconds / 1000).ceil();
        final when = switch (seconds) {
          <= 0 => 'in a moment',
          1 => 'in 1 second',
          <= 60 => 'in $seconds seconds',
          _ => 'in about ${(seconds / 60).ceil()} minutes',
        };
        return PlaybackFailure(
          '$name is rate limiting requests (HTTP 429). Try again $when or use another source.',
        );
      }
      return PlaybackFailure(
        '$name returned HTTP $status during ${cause.operation}. Try again or use another source.',
      );
    }
    if (cause is TimeoutException) {
      return PlaybackFailure('$name took too long to respond. Try again.');
    }
    if (cause is http.ClientException) {
      return PlaybackFailure(
          'Could not connect to $name. Check your connection and try again.');
    }
    if (cause is PlaybackFailure) {
      return PlaybackFailure('$name: ${cause.message}');
    }
    return PlaybackFailure(
        '$name returned an unreadable response. Try another source.');
  }

  factory PlaybackFailure.audio(Object cause, {String? source}) {
    final stream =
        source == null ? 'the audio stream' : 'the $source audio stream';
    if (cause is TimeoutException) {
      return PlaybackFailure('Opening $stream timed out. Try again.');
    }
    // The native error may contain a signed stream URL. Only surface a
    // recognized HTTP status and never copy its raw message into the UI.
    final status = RegExp(
            r'\b(?:HTTP(?:/\d(?:\.\d)?)?(?:\s+(?:status(?: code)?|error))?|status(?: code)?)(?:\s*[:=]\s*|\s+)([45]\d{2})\b',
            caseSensitive: false)
        .firstMatch(cause.toString())
        ?.group(1);
    return PlaybackFailure(status == null
        ? 'The audio player could not start $stream. It may be unavailable or in an unsupported format.'
        : 'The audio player could not open $stream (HTTP $status). Try again or use another source.');
  }

  @override
  String toString() => message;
}

class AddonRequestFailure implements Exception {
  final String operation;
  final int status;
  final Duration? retryAfter;
  const AddonRequestFailure(this.operation, this.status, {this.retryAfter});
}
