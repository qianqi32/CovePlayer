import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/app_version.dart';
import '../../player/platform_channel_contract.dart';
import 'mcp_server_stub.dart' if (dart.library.io) 'mcp_server_io.dart';
import 'mcp_mdns_stub.dart' if (dart.library.io) 'mcp_mdns_io.dart';
import 'mcp_models.dart';
import 'mcp_jsonrpc.dart';
import 'mcp_tool_handlers.dart';
import '../storage/cove_secure_storage.dart';

class McpController extends ChangeNotifier {
  McpController._();
  static final shared = McpController._();
  static bool get supported =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.windows,
        TargetPlatform.linux,
      ].contains(defaultTargetPlatform);
  static const channel = MethodChannel(CovePlatformChannels.mcp);
  static const _key = 'mcpDeviceBearer';
  final _server = McpServer();
  final _mdns = McpMdns();
  final audit = <McpAudit>[];
  McpConfig config = const McpConfig();
  McpTools? _tools;
  String _token = '';
  String? error;
  bool busy = false, running = false;
  List<String> addresses = [];
  bool get android => defaultTargetPlatform == TargetPlatform.android;
  String get platform => android ? 'android' : defaultTargetPlatform.name;
  String get localUrl => 'http://127.0.0.1:${config.port}/mcp';
  String get url => addresses.isEmpty
      ? localUrl
      : 'http://${addresses.first}:${config.port}/mcp';
  String get masked => _token.isEmpty
      ? '尚未生成'
      : '••••••••${_token.substring(_token.length - 4)}';
  void clear() {
    audit.clear();
    notifyListeners();
  }

  Future<void> copy(bool json) => Clipboard.setData(
    ClipboardData(
      text: json
          ? jsonEncode({
              'mcpServers': {
                'CovePlayer': {
                  'type': 'http',
                  'url': url,
                  'headers': {'Authorization': 'Bearer $_token'},
                },
              },
            })
          : _token,
    ),
  );

  Future<void> restore(McpTools tools) async {
    if (!supported) return;
    _tools = tools;
    if (android) {
      channel.setMethodCallHandler((call) async {
        if (call.method == 'mcpStopService') {
          await apply(config.update(enabled: false));
        }
        if (call.method == 'mcpDiscoveryFailed') _discoveryError();
      });
    }
    try {
      final data = await tools.preferences.readMcpSettings();
      config = McpConfig.fromJson(jsonDecode(data ?? '{}'));
      if (config.enabled) await apply(config);
    } on Object {
      error = '无法读取 MCP 配置';
    }
    notifyListeners();
  }

  Future<void> _pending = Future.value();

  Future<void> apply(McpConfig next, {bool reset = false}) {
    return _pending = _pending.then((_) => _apply(next, reset));
  }

  Future<void> _apply(McpConfig next, bool reset) async {
    if (_tools == null) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      if (next.port < 1024 || next.port > 65535) throw const FormatException();
      await _stop();
      config = next;
      await _tools!.preferences.saveMcpSettings(jsonEncode(config.toJson()));
      if (!config.enabled) return;
      final existing = reset ? null : await coveSecureStorage.read(key: _key);
      _token = existing ?? mcpSecret();
      if (existing == null) {
        await coveSecureStorage.write(key: _key, value: _token);
      }
      final version = CoveAppVersion.releaseVersion;
      final rpc = McpRpc(
        version: version,
        platform: platform,
        allowControl: () => config.allowPlaybackControl && running,
        call: _tools!.call,
        audit: (entry) {
          audit.insert(0, entry);
          if (audit.length > 30) audit.removeLast();
          notifyListeners();
        },
      );
      try {
        await _server.start(next, _token, rpc);
      } on Object {
        error = '无法监听端口 ${next.port}，请检查占用或网络权限';
        return;
      }
      running = true;
      if (next.allowLan) await _publish(version);
    } on FormatException {
      error = '端口范围为 1024–65535';
    } on Object {
      try {
        await _stop();
      } on Object {
        error = 'MCP 前台服务停止失败';
        return;
      }
      error = 'MCP 配置或前台服务启动失败';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _publish(String version) async {
    addresses = await mcpAddresses();
    final data = {'port': config.port, 'version': version, 'url': url};
    if (android) await channel.invokeMethod<void>('mcpStartService', data);
    if (addresses.isEmpty) {
      error = '未找到局域网 IPv4 地址';
      return;
    }
    try {
      if (android) {
        await channel.invokeMethod<void>('mcpRegisterMdns', data);
      } else {
        await _mdns.start(
          platform,
          version,
          config.port,
          addresses.first,
          _discoveryError,
        );
      }
    } on Object {
      _mdns.stop();
      _discoveryError();
    }
  }

  void _discoveryError() {
    error = '自动发现不可用，可直接连接地址';
    notifyListeners();
  }

  Future<void> _stop() async {
    final native = android && running && config.allowLan;
    running = false;
    addresses = [];
    _mdns.stop();
    await _server.stop();
    if (native) {
      await channel.invokeMethod<void>('mcpUnregisterMdns');
      await channel.invokeMethod<void>('mcpStopService');
    }
  }

  Future<void> shutdown() async {
    if (android) channel.setMethodCallHandler(null);
    await _pending;
    await _stop();
    _tools?.dispose();
    _tools = null;
  }
}
