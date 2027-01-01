import 'dart:async';

import 'cove_http_client.dart';

import 'dart:math';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;

Duration? parseRetryAfter(String? value, DateTime now) {
  final normalized = value?.trim();
  if (normalized == null || normalized.isEmpty) return null;
  final seconds = int.tryParse(normalized);
  if (seconds != null) {
    return seconds <= 0 ? Duration.zero : Duration(seconds: min(seconds, 120));
  }
  final match = RegExp(
    r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+'
    r'(\d{2}):(\d{2}):(\d{2})\s+GMT$',
  ).firstMatch(normalized);
  if (match == null) return null;
  const months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };
  final month = months[match.group(2)!.toLowerCase()];
  if (month == null) return null;
  final date = DateTime.utc(
    int.parse(match.group(3)!),
    month,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
  );
  final duration = date.difference(now.toUtc());
  return duration.isNegative ? Duration.zero : duration;
}

class OriginTrafficGate {
  static final instance = OriginTrafficGate();
  final _queues = <(String, bool), _OriginQueue>{};
  final _cooldowns = <String, DateTime>{};
  final _failures = <String, int>{};
  final _servers = <String, String>{};
  void Function(String origin)? onCooldown;

  void bind(String server, Uri uri) => _servers[server] = uri.origin;
  String? originFor(String server) => _servers[server];

  Duration remaining(String origin) {
    final delay = _cooldowns[origin]?.difference(clock.now());
    if (delay == null || delay.isNegative) {
      _cooldowns.remove(origin);
      return Duration.zero;
    }
    return delay;
  }

  void response(Uri uri, int status, String? retryAfter) {
    final key = uri.origin;
    if (status != 429 && !(status == 503 && retryAfter != null)) {
      if (status < 400 && remaining(key) == Duration.zero) {
        _failures.remove(key);
      }
      return;
    }
    final now = clock.now();
    final exponent = _failures[key] ?? 0;
    _failures[key] = min(exponent + 1, 5);
    final delay =
        parseRetryAfter(retryAfter, now) ??
        Duration(milliseconds: (5000 << exponent) + Random().nextInt(1000));
    final end = now.add(
      Duration(milliseconds: delay.inMilliseconds.clamp(5000, 120000)),
    );
    if (_cooldowns[key]?.isAfter(end) != true) _cooldowns[key] = end;
    onCooldown?.call(key);
  }

  Future<T> run<T>(
    Uri uri,
    Future<T> Function() request, {
    bool image = false,
    bool playback = false,
    bool background = false,
    Future<void>? abort,
  }) async {
    if (background || image) {
      while (remaining(uri.origin) > Duration.zero) {
        final delay = Future<void>.delayed(remaining(uri.origin));
        if (abort == null) {
          await delay;
        } else if (await Future.any([
          delay.then((_) => false),
          abort.then((_) => true),
        ])) {
          throw http.RequestAbortedException(uri);
        }
      }
    }
    final key = (uri.origin, image);
    final queue = _queues.putIfAbsent(key, () => _OriginQueue(image));
    final ticket = Completer<void>();
    final waiting = playback ? queue.priority : queue.normal;
    waiting.add(ticket);
    abort?.then((_) {
      if (waiting.remove(ticket)) {
        if (queue.normal.isEmpty) {
          queue.timer?.cancel();
          queue.timer = null;
        }
        ticket.completeError(http.RequestAbortedException(uri));
      }
    });
    queue.pump();
    await ticket.future;
    if ((background || image) && remaining(uri.origin) > Duration.zero) {
      queue.active--;
      queue.pump();
      return run(
        uri,
        request,
        image: image,
        background: background,
        abort: abort,
      );
    }
    try {
      return await request();
    } finally {
      queue.active--;
      queue.pump();
      if (queue.active == 0 &&
          queue.timer == null &&
          queue.next.isBefore(clock.now())) {
        _queues.remove(key);
      }
    }
  }
}

class _OriginQueue {
  _OriginQueue(this.image);
  final bool image;
  final normal = <Completer<void>>[];
  final priority = <Completer<void>>[];
  var active = 0;
  Timer? timer;
  var next = DateTime.fromMillisecondsSinceEpoch(0);

  void pump() {
    while (active < (image ? 6 : 3) &&
        (normal.isNotEmpty || priority.isNotEmpty)) {
      final delay = next.difference(clock.now());
      if (priority.isEmpty && delay > Duration.zero) {
        timer ??= Timer(delay, () {
          timer = null;
          pump();
        });
        return;
      }
      if (!image) next = clock.now().add(const Duration(milliseconds: 65));
      active++;
      (priority.isEmpty ? normal : priority).removeAt(0).complete();
    }
  }
}

class OriginImageClient extends http.BaseClient {
  final _client = CoveNetworkSecurity.createClient();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final gate = OriginTrafficGate.instance;
    return gate.run(request.url, () async {
      final response = await _client.send(request);
      gate.response(
        request.url,
        response.statusCode,
        response.headers['retry-after'],
      );
      final bytes = await response.stream.toBytes();
      return http.StreamedResponse(
        Stream.value(bytes),
        response.statusCode,
        contentLength: bytes.length,
        headers: response.headers,
        request: request,
      );
    }, image: true);
  }

  @override
  void close() => _client.close();
}
