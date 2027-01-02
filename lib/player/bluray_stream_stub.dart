class BlurayStream {
  Map<String,Object>? get index => null;
  List<Duration> get chapters => const [];
  Future<String> open(Uri uri, Map<String, String> headers,{bool indexed=false}) =>
      throw UnsupportedError('浏览器不支持蓝光 ISO');
  Future<void> dispose() async {}
}
