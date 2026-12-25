import 'dart:async';

import 'server.dart';

class MediaChange {
  const MediaChange(this.server, {required this.libraryChanged});

  final Server server;
  final bool libraryChanged;

  bool matches(Server? other) =>
      other != null &&
      server.id == other.id &&
      server.userId == other.userId &&
      server.token == other.token &&
      server.url == other.url;

  static final _events = StreamController<MediaChange>.broadcast();
  static Stream<MediaChange> get events => _events.stream;

  void publish() => _events.add(this);
}
