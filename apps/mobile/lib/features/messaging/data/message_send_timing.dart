import 'dart:async';

import 'package:flutter/foundation.dart';

const messageSendTimingZoneKey = #tobyMessageSendTiming;

/// Opt-in development/profile diagnostics. No message content, identity,
/// token, URL or operation key is logged. No production logging.
class MessageSendTiming {
  MessageSendTiming() : _clock = Stopwatch()..start();
  final Stopwatch _clock;

  static MessageSendTiming? get current =>
      Zone.current[messageSendTimingZoneKey] as MessageSendTiming?;

  static MessageSendTiming? start() {
    if (kReleaseMode || !const bool.fromEnvironment('TOBY_MESSAGE_TIMINGS')) {
      return null;
    }
    final timing = MessageSendTiming();
    timing.mark('T0 tap');
    return timing;
  }

  void mark(String boundary) => debugPrint(
    'message-send $boundary +${_clock.elapsedMicroseconds / 1000}ms',
  );
}

/// Debug-only interaction timing that never records message content, identity,
/// URLs, tokens, or upload credentials.
class MessageInteractionTiming {
  static Stopwatch? start(String boundary) {
    if (!kDebugMode) return null;
    final clock = Stopwatch()..start();
    debugPrint('message-interaction $boundary +0ms');
    return clock;
  }

  static void mark(Stopwatch? clock, String boundary) {
    if (!kDebugMode || clock == null) return;
    debugPrint(
      'message-interaction $boundary +${clock.elapsedMicroseconds / 1000}ms',
    );
  }
}
