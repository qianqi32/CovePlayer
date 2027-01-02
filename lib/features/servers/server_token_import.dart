part of 'server_authenticator.dart';

extension ServerTokenImport on ServerAuthenticator {
  Future<Server> authenticateDraft(
    BatchServerDraft draft,
    List<Server> existing,
  ) async {
    if (serverImportUrl(draft.url) == null ||
        draft.allRoutes.length > 64 ||
        draft.allRoutes.any((r) => serverImportUrl(r.url) == null)) {
      throw const ServerAuthenticationException('无效的服务器地址或线路');
    }
    if (draft.password.isNotEmpty || draft.accessToken.isEmpty) {
      if (draft.username.trim().isEmpty) {
        throw const ServerAuthenticationException('请填写用户名');
      }
      return login(
        kind: draft.kind,
        serverUrl: draft.url,
        username: draft.username,
        password: draft.password,
      );
    }
    final device = _newDeviceId();
    final url = _normalizeUrl(draft.url);
    final token = draft.accessToken.trim();
    final id = draft.userId;
    if (token.isEmpty ||
        RegExp(r'[\x00-\x20"\\\x7f]').hasMatch(token) ||
        (id.isNotEmpty && !RegExp(r'^[\w-]+$').hasMatch(id))) {
      throw const ServerAuthenticationException('令牌或用户 ID 格式无效');
    }
    final candidate = Server(
      id: '',
      kind: draft.kind,
      url: url,
      deviceId: device,
      token: token,
      userId: id,
      userName: draft.username,
    );
    Future<Map> get(String path) async {
      final response = await _request(
        method: 'GET',
        uri: Uri.parse('$url$path'),
        followRedirects: false,
        headers: mediaServerAuthorizationHeaders(candidate),
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ServerAuthenticationException('令牌已失效，请填写密码重新登录');
      }
      if (response.statusCode != 200) {
        throw const ServerAuthenticationException('服务器无法验证令牌');
      }
      final body = jsonDecode(response.body);
      if (body is! Map) throw const ServerAuthenticationException('无效的服务器响应');
      return body;
    }

    if (draft.kind == ServerKind.plex) {
      final root = (await get('/'))['MediaContainer'];
      final machine = root is Map ? root['machineIdentifier'] : null;
      if (machine is! String ||
          machine.isEmpty ||
          (await get('/library/sections'))['MediaContainer'] is! Map) {
        throw const ServerAuthenticationException('Plex 身份校验失败');
      }
      final prior = existing
          .where(
            (s) =>
                s.kind == ServerKind.plex &&
                s.id.startsWith('plex:$machine:') &&
                s.token == token,
          )
          .firstOrNull;
      final account = prior?.userId ?? (id.isEmpty ? 'local-$device' : id);
      return Server(
        id: 'plex:$machine:$account',
        kind: draft.kind,
        url: url,
        token: token,
        userId: account,
        deviceId: device,
        userName: draft.username.isEmpty ? 'Plex' : draft.username,
        serverName: root['friendlyName'],
        verifiedRouteUrls: [url],
      );
    }
    final user = await get(id.isEmpty ? '/Users/Me' : '/Users/$id');
    final userId = user['Id']?.toString() ?? '';
    final name = user['Name'];
    if (!RegExp(r'^[\w-]+$').hasMatch(userId) ||
        (id.isNotEmpty && id != userId) ||
        name is! String ||
        name.trim().isEmpty) {
      throw const ServerAuthenticationException('令牌与用户身份不匹配');
    }
    final info = await _publicServerInfo(url, '');
    final identity = '$url::$userId';
    return Server(
      id: draft.kind == ServerKind.fnos ? 'fnos:$identity' : identity,
      kind: draft.kind,
      url: url,
      token: token,
      userId: userId,
      userName: name.trim(),
      deviceId: device,
      instanceId: info?['Id']?.toString(),
      serverName: info?['ServerName'],
      icon: _defaultIcon(draft.kind, url, userId, user['PrimaryImageTag']),
    );
  }
}
