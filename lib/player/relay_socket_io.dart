import 'dart:io';

bool isRelaySocketError(Object error) => error is SocketException;
