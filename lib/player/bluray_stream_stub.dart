class BlurayStream {
  List<Duration> get chapters => const [];
  Future<String> open(Uri uri, Map<String, String> headers) =>
      throw UnsupportedError('浏览器不支持蓝光 ISO');
  Future<void> dispose() async {}
}
