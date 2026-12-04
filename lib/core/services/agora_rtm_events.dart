import 'package:flutter/foundation.dart';

/// Outcome of a presence change on a channel — emitted to UI listeners.
@immutable
class PresenceUpdate {
  const PresenceUpdate({
    required this.matchId,
    required this.account,
    required this.isOnline,
  });

  final String matchId;
  final String account;
  final bool isOnline;
}

/// "User X is typing on channel C" — emitted whenever a peer publishes a
/// `{kind:"typing"}` payload. Consumer combines with a debounce timer to
/// show / hide the indicator.
@immutable
class TypingEvent {
  const TypingEvent({required this.matchId, required this.account});

  final String matchId;
  final String account;
}
