import 'dart:async';

import 'package:arena/core/services/agora_rtm_events.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Version web d'[AgoraRtmService] : jamais connectée. `connect()` échoue,
/// ce que le chat traite déjà comme « RTM indisponible » (cf. `chat_page`).
class AgoraRtmService {
  final _typingCtrl = StreamController<TypingEvent>.broadcast();
  final _presenceCtrl = StreamController<PresenceUpdate>.broadcast();

  Stream<TypingEvent> get typingEvents => _typingCtrl.stream;
  Stream<PresenceUpdate> get presenceEvents => _presenceCtrl.stream;
  bool get isConnected => false;

  Future<void> connect() async =>
      throw UnsupportedError('Agora RTM indisponible sur le web');
  Future<void> joinMatchChannel(String matchId) async {}
  Future<void> leaveMatchChannel(String matchId) async {}
  Future<void> sendTyping(String matchId) async {}

  Future<void> dispose() async {
    await _typingCtrl.close();
    await _presenceCtrl.close();
  }
}

final agoraRtmServiceProvider = Provider<AgoraRtmService>((ref) {
  final service = AgoraRtmService();
  ref.onDispose(service.dispose);
  return service;
});
