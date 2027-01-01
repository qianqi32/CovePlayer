enum SyncplayConnectionState { disconnected, connecting, connected, reconnecting }

class SyncplayConfig {
  const SyncplayConfig({
    required this.host,
    this.port = 8999,
    required this.username,
    required this.room,
    this.password,
    this.useTls = true,
    this.chatAsOverlay = true,
  });
  final String host;
  final int port;
  final String username;
  final String room;
  final String? password;
  final bool useTls;
  final bool chatAsOverlay;
}

class SyncplayThresholds {
  const SyncplayThresholds({
    this.slowdownThreshold = 1.5,
    this.slowdownResetThreshold = .1,
    this.slowdownRate = .95,
    this.rewindThreshold = 4,
    this.fastforwardThreshold = 5,
  });
  final double slowdownThreshold;
  final double slowdownResetThreshold;
  final double slowdownRate;
  final double rewindThreshold;
  final double fastforwardThreshold;
}

class SyncplayPeer {
  const SyncplayPeer({required this.username, this.fileName, this.durationSeconds, this.isReady});
  final String username;
  final String? fileName;
  final double? durationSeconds;
  final bool? isReady;
}

class SyncplayChatMessage {
  const SyncplayChatMessage({required this.sender, required this.message, required this.timestamp, this.isSystem = false});
  final String sender;
  final String message;
  final DateTime timestamp;
  final bool isSystem;
}
