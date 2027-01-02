import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:cove_player/app/mcp_tools.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/mcp/mcp_models.dart';
import 'package:cove_player/core/mcp/mcp_network.dart';
import 'package:cove_player/core/mcp/mcp_jsonrpc.dart';
import 'package:cove_player/core/mcp/mcp_server_io.dart';
import 'package:cove_player/core/mcp/mcp_mdns_io.dart';
import 'package:cove_player/core/mcp/mcp_playback_bridge.dart';
import 'package:cove_player/player/platform_channel_contract.dart';

void main() {
  test('首次开启允许局域网控播，保留旧用户权限及手动接口', () {
    final fresh = McpConfig.fromJson({}).update(enabled: true);
    expect(
      [fresh.allowLan, fresh.allowPlaybackControl, fresh.allowWatchUpdates],
      [true, true, false],
    );
    final old = McpConfig.fromJson({
      'enabled': true,
      'allowLan': false,
      'allowPlaybackControl': true,
    });
    expect(old.allowLan, false);
    expect(old.allowWatchUpdates, true);
    final saved = McpConfig.fromJson(
      old.update(watch: false, network: 'tun0').update(port: 2345).toJson(),
    );
    expect(saved.allowWatchUpdates, false);
    expect(saved.network, 'tun0');
    expect(
      McpConfig.fromJson({'enabled': true, 'allowPlaybackControl': false})
          .allowPlaybackControl,
      false,
    );
  });
  test('Wi-Fi 优先于虚拟网卡和有线，移动网络不参与，隧道需手动选择', () {
    final list = mcpNetworks(
      [
        (name: 'tun0', ip: '10.0.0.1'),
        (name: 'vEthernet (WSL)', ip: '172.16.0.1'),
        (name: 'eth0', ip: '192.168.1.2'),
        (name: 'rmnet0', ip: '10.1.2.3'),
        (name: 'wifi-device', ip: '192.168.1.3'),
        (name: 'Tailscale', ip: '100.64.1.2'),
      ],
      {'192.168.1.3': 'wifi'},
    );
    expect(list, hasLength(5));
    expect(selectMcpNetwork(list, '')?.name, 'wifi-device');
    expect(selectMcpNetwork(list, 'tun0')?.ip, '10.0.0.1');
    expect(selectMcpNetwork(list, 'Tailscale')?.ip, '100.64.1.2');
    expect(
      selectMcpNetwork(list.where((e) => e.priority == 4).toList(), ''),
      isNull,
    );
    expect(selectMcpNetwork(list, 'offline'), isNull);
  });
  final secret = mcpSecret();
  final log = <McpAudit>[];
  bool writable = false, watch = false;
  final calls = <String>[];
  final rpc = McpRpc(
    version: 'test',
    platform: 'windows',
    allowControl: () => writable,
    allowWatchUpdates: () => watch,
    audit: log.add,
    call: (name, args) async {
      calls.add(name);
      if (name == 'get_playback_state') {
        return McpPlaybackBridge.run(name, args);
      }
      return <dynamic>[];
    },
  );
  Json message(String method, [Json? params]) => {
    'jsonrpc': '2.0',
    'id': 1,
    'method': method,
    'params': ?params,
  };
  Future<Json> invoke(String method, [Json? params]) async =>
      (await rpc.handle(message(method, params), '127.0.0.1'))!['result'];
  test('两代 MCP、十工具、三资源及只读门控', () async {
    expect((await invoke('initialize'))['protocolVersion'], '2025-03-26');
    expect(
      (await invoke('initialize', {
        'protocolVersion': '2024-11-05',
      }))['protocolVersion'],
      '2024-11-05',
    );
    expect(
      await rpc.handle({
        'jsonrpc': '2.0',
        'method': 'notifications/initialized',
      }, '127.0.0.1'),
      isNull,
    );
    expect(await invoke('ping'), isEmpty);
    writable = false;
    expect((await invoke('tools/list'))['tools'], hasLength(6));
    writable = true;
    watch = false;
    final normal = (await invoke('tools/list'))['tools'] as List;
    expect(normal, hasLength(9));
    expect(
      normal.map((t) => t['name']),
      isNot(contains('update_watch_status')),
    );
    expect(
      (await invoke('tools/call', {
        'name': 'update_watch_status',
        'arguments': {'serverId': 's', 'itemId': 'm', 'played': true},
      }))['isError'],
      true,
    );
    watch = true;
    final tools = (await invoke('tools/list'))['tools'] as List;
    expect(tools.length, 10);
    final args = <Json>[
      {},
      {'query': 'movie'},
      {},
      {'serverId': 's', 'itemId': 'm'},
      {},
      {},
      {'serverId': 's', 'itemId': 'm'},
      {'action': 'set_speed', 'speed': 2},
      {'subtitleIndex': -1},
      {'serverId': 's', 'itemId': 'm', 'played': true},
    ];
    for (final (i, tool) in tools.indexed) {
      final p = {'name': tool['name'], 'arguments': args[i]};
      writable = false;
      final count = calls.length;
      expect((await invoke('tools/call', p))['isError'], i >= 6);
      expect(calls.length, count + (i >= 6 ? 0 : 1));
      writable = true;
      expect((await invoke('tools/call', p))['isError'], false);
      expect(calls.last, tool['name']);
    }
    for (final args in [
      {'query': 'film', 'limit': 51},
      {'query': 'film', 'url': 'https://example.org'},
    ]) {
      final result = await rpc.handle(
        message('tools/call', {'name': 'search_media', 'arguments': args}),
        '127.0.0.1',
      );
      expect(result!['error']['code'], -32602);
    }
    final resources = (await invoke('resources/list'))['resources'] as List;
    expect(resources.length, 3);
    for (final resource in resources) {
      final result = await invoke('resources/read', resource);
      expect(result['contents'][0]['uri'], resource['uri']);
      expect(jsonEncode(result), isNot(contains(secret)));
    }
    expect(log.any((e) => !e.success), isTrue);
  });
  test('脱敏保留字幕名、简介和非敏感 URL 参数', () {
    const label = 'Frieren_S01E04_1080p_BluRay_x265_CHS.ass';
    expect(mcpText(label), label);
    expect(mcpText('user:pass@host'), '[redacted]@host');
    expect(mcpText('简介 Cookie: id=$secret 结尾'), '简介 Cookie: [redacted] 结尾');
    expect(
      mcpText('简介 https://media.example/a?lang=zh EN'),
      '简介 https://media.example/a?lang=zh EN',
    );
    expect(
      mcpText(
        '播放 https://user:pass@host/x?api_key=$secret&lang=zh&X-Emby-Token=$secret 结束',
      ),
      '播放 https://[redacted]@host/x?api_key=[redacted]&lang=zh&X-Emby-Token=[redacted] 结束',
    );
    for (final key in [
      'token',
      'secret',
      'password',
      'cookie',
      'X-Plex-Token',
      'access_token',
    ]) {
      expect(mcpText('标题 $key=$secret 后续'), '标题 $key=[redacted] 后续');
    }
    expect(
      mcpText('Authorization: Bearer $secret 后续'),
      'Authorization: [redacted] 后续',
    );
    expect(
      mcpText('Cookie: id=$secret; key=$secret\n片名'),
      'Cookie: [redacted]\n片名',
    );
  });

  test('兼容 Plex 媒体 ID，仍限制服务器别名和路径穿越', () async {
    Future<Json?> detail(String id, {String server = 's'}) => rpc.handle(
      message('tools/call', {
        'name': 'get_media_detail',
        'arguments': {'serverId': server, 'itemId': id},
      }),
      '127.0.0.1',
    );
    for (final id in [
      'collection:17',
      '/library/metadata/42',
      'plex://movie/ab.12',
    ]) {
      expect((await detail(id))!['result']['isError'], false);
    }
    for (final id in [
      'x y',
      'x\n',
      'x\u0000y',
      '../x',
      'a..b',
      'x?y',
      'x#y',
      'https://host/path',
      '%2e%2e/x',
    ]) {
      expect((await detail(id))!['error']['code'], -32602);
    }
    expect((await detail('v', server: 's/x'))!['error']['code'], -32602);
  });

  test('来源、凭据、发现记录和平台契约', () {
    for (final ip in ['127.0.0.1', '192.168.1.2', '10.0.0.1', '172.16.0.1']) {
      expect(privateAddress(ip), isTrue);
    }
    for (final ip in [
      '8.8.8.8',
      '169.254.1.2',
      '172.32.0.1',
      '192.168.1.256',
      'localhost.example.org',
    ]) {
      expect(privateAddress(ip), isFalse);
    }
    expect(allowedOrigin('http://[::1]:8080'), isTrue);
    expect(allowedOrigin('http://[::2]'), isFalse);
    expect(allowedOrigin('http://localhost:8080'), isTrue);
    expect(allowedOrigin('https://localhost.example.org'), isFalse);
    expect(allowedOrigin('https://evil.example@localhost'), isFalse);
    expect(bearerMatches('bearer $secret', secret), isTrue);
    expect(bearerMatches('BeArEr A$secret', 'a$secret'), isFalse);
    expect(bearerMatches('Bearer $secret', secret), isTrue);
    for (final value in [
      'Cookie: $secret',
      'https://host/?api_key=$secret',
      'password=$secret',
      'Bearer $secret',
    ]) {
      expect(mcpText(value), contains('[redacted]'));
      expect(mcpText(value), isNot(contains(secret)));
    }
    final alias = McpPlaybackBridge.serverId('https://server.example::$secret');
    expect(alias, isNot(contains('server.example')));
    expect(
      McpPlaybackBridge.serverId('https://server.example::$secret'),
      alias,
    );
    final record = latin1.decode(
      mcpAdvertisement('windows', '1.0', '192.168.1.20', 18932),
    );
    for (final key in [
      '_coveplayer-mcp',
      '_tcp',
      'path=/mcp',
      'auth=bearer',
      'platform=windows',
    ]) {
      expect(record, contains(key));
    }
    expect(record, isNot(contains(secret)));
    final native = File(
      'android/app/src/main/kotlin/com/coveplayer/app/McpForegroundService.kt',
    ).readAsStringSync();
    expect(native, contains(CovePlatformChannels.mcp));
    for (final method in CovePlatformChannels.mcpMethods) {
      expect(native, contains('"$method"'));
    }
    final backup = File('lib/core/storage/app_preferences_backup.dart')
        .readAsStringSync();
    expect(backup, isNot(contains('mcpDevice')));
    final bridge = File('tool/cove_mcp_bridge.mjs').readAsStringSync();
    for (final key in [
      'COVE_MCP_TOKEN',
      'COVE_MCP_URL',
      'MCP-Session-Id',
      "redirect: 'error'",
    ]) {
      expect(bridge, contains(key));
    }
  });
  test('Node stdio 经 HTTP 调用应用工具并关闭会话', () async {
    final session = SessionController(SessionStore(), ServerAuthenticator());
    final tools = AppMcpTools(
      session,
      AppPreferences(),
      GlobalKey<NavigatorState>(),
    );
    final server = McpServer();
    final endpoint = McpRpc(
      version: 'test',
      platform: 'windows',
      allowControl: () => false,
      allowWatchUpdates: () => false,
      audit: (_) {},
      call: tools.call,
    );
    await server.start(
      const McpConfig(port: 0, allowLan: false),
      secret,
      endpoint,
    );
    addTearDown(() async {
      await server.stop();
      tools.dispose();
      session.dispose();
    });
    final node = await Process.start(
      'node',
      ['tool/cove_mcp_bridge.mjs'],
      environment: {
        'COVE_MCP_URL': 'http://127.0.0.1:${server.port}/mcp',
        'COVE_MCP_TOKEN': secret,
      },
    );
    final output = node.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .toList();
    final errors = node.stderr.drain<void>();
    for (final request in [
      message('initialize'),
      message('notifications/initialized')..remove('id'),
      message('tools/list'),
      message('tools/call', {'name': 'list_servers'}),
      message('resources/read', {'uri': 'cove://player/now-playing'}),
    ]) {
      node.stdin.writeln(jsonEncode(request));
    }
    await node.stdin.close();
    expect(await node.exitCode, 0);
    await errors;
    final lines = await output;
    expect(lines.join().contains(secret), isFalse);
    final replies = lines.map((line) => jsonDecode(line)['result']).toList();
    expect(replies[0]['protocolVersion'], '2025-03-26');
    expect(replies[1]['tools'], hasLength(6));
    expect(replies[2]['content'][0]['text'], '[]');
    expect(jsonDecode(replies[3]['contents'][0]['text'])['active'], false);
    expect(endpoint.sessions, isEmpty);
  });
  test('真实回环 HTTP 认证、请求限制和会话结束', () async {
    writable = true;
    final server = McpServer();
    await server.start(const McpConfig(port: 0, allowLan: false), secret, rpc);
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
    });
    Future<(int, String, String?)> send(
      String verb, {
      String path = '/mcp',
      String? origin,
      String? session,
      bool auth = true,
      Object? body,
    }) async {
      final req = await client.openUrl(
        verb,
        Uri.parse('http://127.0.0.1:${server.port}$path'),
      );
      if (auth) req.headers.set('Authorization', 'bearer $secret');
      if (origin != null) req.headers.set('Origin', origin);
      if (session != null) req.headers.set('MCP-Session-Id', session);
      if (body != null) {
        final data = utf8.encode(jsonEncode(body));
        req.contentLength = data.length;
        req.add(data);
      }
      final res = await req.close();
      return (
        res.statusCode,
        await res.transform(utf8.decoder).join(),
        res.headers.value('MCP-Session-Id'),
      );
    }

    expect((await send('GET', path: '/health', auth: false)).$1, 200);
    expect((await send('POST', auth: false)).$1, 401);
    expect((await send('POST', origin: 'https://example.org')).$1, 403);
    expect((await send('POST', body: 'a' * maxMcpBody)).$1, 413);
    expect((await send('GET')).$1, 405);
    final hello = await send(
      'POST',
      path: '/mcp?client=local',
      origin: 'http://[::1]:8080',
      body: message('initialize'),
    );
    expect(hello.$3, isNotNull);
    expect(
      (await send('POST', body: message('tools/list'), session: hello.$3)).$2,
      contains('select_track'),
    );
    expect(
      (await send(
        'POST',
        body: message('tools/call', {'name': 'list_servers'}),
      )).$2,
      contains('isError'),
    );
    expect((await send('DELETE', session: hello.$3)).$1, 204);
    expect(
      (await send('POST', body: message('ping'), session: hello.$3)).$1,
      404,
    );
  });
}
