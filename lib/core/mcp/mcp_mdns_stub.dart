Future<List<({String name, String ip})>> mcpAddresses() async => [];

class McpMdns {
  Future<void> start(
    String platform,
    String version,
    int port,
    String ip,
    void Function() failed,
  ) async => throw UnsupportedError('MCP');
  void stop() {}
}
