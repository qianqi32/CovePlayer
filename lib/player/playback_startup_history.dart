import 'dart:convert';

import 'package:flutter/foundation.dart';

class PlaybackStartupHistory extends ChangeNotifier {
  static final shared = PlaybackStartupHistory();
  final _items = <Map<String, Object>>[];
  List<Map<String, Object>> get items => List.unmodifiable(_items);

  void record(String engine, Map<String, Object> metrics) {
    _items.insert(
      0,
      Map.unmodifiable({
        'engine': const {'MPV', 'MDK', 'Media3', 'Web'}.contains(engine)
            ? engine
            : '其他',
        for (final key in const [
          't_negotiate',
          't_engine_init',
          't_redirect',
          't_http_response',
          't_first_frame',
          't_total',
        ])
          if (metrics[key] is int) key: metrics[key]!,
        for (final key in const [
          'detail_prewarm',
          'redirect_cache',
          'head_cache',
        ])
          key: metrics[key] == true,
      }),
    );
    if (_items.length > 10) _items.removeLast();
    notifyListeners();
  }

  String get report => _items.isEmpty
      ? ''
      : '\nPlayback startup (ms)\n${jsonEncode(_items.take(3).toList())}';

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
