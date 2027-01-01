import 'mcp_models.dart';
import 'mcp_jsonrpc.dart';

class McpServer {
  Future<void> start(McpConfig config, String token, McpRpc rpc) async =>
      throw UnsupportedError('MCP');
  Future<void> stop() async {}
}
