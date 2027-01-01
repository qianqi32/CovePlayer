import 'dart:async';

import 'trusted_certificates_page.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../ui/cove_cupertino_switch.dart';
import 'server.dart';
import 'plex_login.dart';
import 'server_authenticator.dart';
import 'server_routes_page.dart';
import 'session_controller.dart';

import 'server_kind_icon.dart';
import '../../app/cove_fluent.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/network/cove_http_client.dart';
part 'login_cupertino_page.dart';
part 'login_cupertino_controls.dart';
part 'login_cupertino_sheet.dart';
part 'desktop_add_resource_dialog.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.sessionController,
    this.embedded = false,
    this.windowsDialog = false,
    this.cupertinoSheet = false,
    this.cupertinoPage = false,
    this.initialKind = ServerKind.emby,
    this.preferences,
    this.onFileSource,
    this.initialServer,
    this.initialSavedPassword,
    this.savedPasswordLoaded = false,
    this.reauthenticate = false,
  });

  final SessionController sessionController;
  final bool embedded;
  final bool windowsDialog;
  final bool cupertinoSheet;
  final bool cupertinoPage;
  final ServerKind initialKind;
  final AppPreferences? preferences;
  final ValueChanged<String>? onFileSource;
  final Server? initialServer;
  final String? initialSavedPassword;
  final bool savedPasswordLoaded;
  final bool reauthenticate;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _hostController = TextEditingController();
  final _portController = TextEditingController();
  final _pathController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _hostFocus = FocusNode(debugLabel: 'server host');
  final _usernameFocus = FocusNode(debugLabel: 'server username');
  final _passwordFocus = FocusNode(debugLabel: 'server password');
  var _scheme = 'https';
  var _submitting = false;
  Completer<void>? _quickCancel;
  String? _quickCode;
  var _testingConnection = false;
  var _passwordVisible = false;
  var _normalizingHost = false;
  var _hostInputLength = 0;
  var _passwordEdited = false;
  var _advancedSettingsExpanded = false;
  String? _savedPassword;
  Server? _editingServer;
  var _draftManualRoutes = <ServerRoutePreference>[];
  var _draftRouteOrder = <String>[];
  var _draftVerifiedRouteUrls = <String>[];
  var _draftHiddenRouteUrls = <String>[];

  bool get _editing => widget.initialServer != null;
  bool get _busy => _submitting || _testingConnection;
  bool get _usesCupertinoPage =>
      widget.cupertinoPage ||
      (!widget.cupertinoSheet &&
          !widget.embedded &&
          !widget.windowsDialog &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino);
  ServerKind? _pickedKind;
  ServerKind get _kind =>
      widget.initialServer?.kind ?? _pickedKind ?? widget.initialKind;
  void _pickKind(ServerKind kind) {
    if (_busy || _editing || _kind == kind) return;
    setState(() {
      _pickedKind = kind;
      _scheme = kind == ServerKind.fnos ? 'http' : 'https';
      _portController.text = kind == ServerKind.fnos
          ? '8005'
          : _defaultPortFor(_scheme).toString();
      _passwordController.clear();
      _passwordVisible = false;
    });
  }

  @override
  void initState() {
    super.initState();
    if (_kind == ServerKind.plex) return;
    if (_kind == ServerKind.fnos) _scheme = 'http';
    final server = widget.initialServer;
    if (server == null) {
      _portController.text = _kind == ServerKind.fnos
          ? '8005'
          : _defaultPortFor(_scheme).toString();
      return;
    }
    _editingServer = server;
    _noteController.text = server.note;
    final uri = Uri.tryParse(server.originUrl);
    if (uri == null) return;
    _scheme = uri.scheme == 'http' ? 'http' : 'https';
    _hostController.text = uri.host;
    _hostInputLength = uri.host.length;
    _portController.text =
        '${uri.hasPort ? uri.port : _defaultPortFor(_scheme)}';
    _pathController.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
    _displayNameController.text = server.serverName ?? '';
    _usernameController.text = server.userName;
    if (widget.savedPasswordLoaded) {
      _savedPassword = widget.initialSavedPassword;
    } else {
      _restoreSavedPassword(server);
    }
  }

  Future<void> _restoreSavedPassword(Server server) async {
    final password = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    setState(() => _savedPassword = password);
  }

  @override
  void dispose() {
    _cancelQuickConnect();
    _hostController.dispose();
    _portController.dispose();
    _pathController.dispose();
    _displayNameController.dispose();
    _noteController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _hostFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  int _defaultPortFor(String scheme) => scheme == 'http' ? 80 : 443;

  String _pastedPort(Uri uri, String input) {
    if (_kind != ServerKind.fnos || uri.hasPort) return uri.port.toString();
    // Uri 会将显式的 :80 和 :443 归一化，仍需保留用户的选择。
    final authority = input
        .trim()
        .split('://')
        .last
        .split(RegExp(r'[/?#]'))
        .first;
    if (RegExp(r':\d+$').hasMatch(authority)) return uri.port.toString();
    if (RegExp(r'/v/?$', caseSensitive: false).hasMatch(uri.path)) {
      return uri.port.toString();
    }
    final current = _portController.text.trim();
    return current.isEmpty ? '8005' : current;
  }

  Uri? _parseHostInput(String value) {
    final input = value.trim();
    if (input.isEmpty) return null;
    final withScheme = input.contains('://') ? input : '$_scheme://$input';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  void _handleHostChanged(String value) {
    // 仅整段输入时拆分地址，避免打断逐字输入和输入法组合文本。
    final inserted = value.length - _hostInputLength;
    _hostInputLength = value.length;
    if (inserted > 1 && _hostController.value.composing.isCollapsed) {
      _normalizeHostInput();
    }
  }

  void _normalizeHostInput() {
    if (_normalizingHost) return;
    final value = _hostController.text;
    final uri = _parseHostInput(value);
    if (uri == null || !value.contains('://')) return;
    _normalizingHost = true;
    _hostInputLength = uri.host.length;
    setState(() {
      _scheme = uri.scheme;
      _hostController.value = TextEditingValue(
        text: uri.host,
        selection: TextSelection.collapsed(offset: uri.host.length),
      );
      _portController.text = _pastedPort(uri, value);
      _pathController.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
    });
    _normalizingHost = false;
  }

  void _setScheme(String value) {
    final oldDefault = _defaultPortFor(_scheme);
    final currentPort = _portController.text.trim();
    setState(() {
      _scheme = value;
      if (currentPort.isEmpty || currentPort == '$oldDefault') {
        _portController.text = '${_defaultPortFor(value)}';
      }
    });
  }

  String _serverUrl() {
    final endpoint = _parseHostInput(_hostController.text);
    if (endpoint == null) throw const FormatException('invalid host');
    final port = _kind == ServerKind.fnos
        ? int.tryParse(_pastedPort(endpoint, _hostController.text))
        : endpoint.hasPort
        ? endpoint.port
        : int.tryParse(_portController.text.trim());
    final pastedPath = endpoint.path.replaceAll(RegExp(r'^/+|/+$'), '');
    final path =
        (pastedPath.isNotEmpty ? pastedPath : _pathController.text.trim())
            .replaceAll(RegExp(r'^/+|/+$'), '');
    return Uri(
      scheme: endpoint.scheme,
      host: endpoint.host,
      port: port == null || port <= 0 ? null : port,
      path: path,
    ).toString().replaceFirst(RegExp(r'/$'), '');
  }

  bool _credentialsChanged(Server server, String serverUrl) {
    return !_sameServerUrl(serverUrl, server.originUrl) ||
        _usernameController.text.trim() != server.userName.trim() ||
        _passwordEdited;
  }

  String get _passwordForAuthentication =>
      _passwordEdited ? _passwordController.text : _savedPassword ?? '';

  String? get _savedPasswordMask {
    final password = _savedPassword;
    if (password == null || password.isEmpty || _passwordEdited) return null;
    return List<String>.filled(password.length, '•').join();
  }

  void _togglePasswordVisibility() {
    final savedPassword = _savedPassword;
    if (!_passwordVisible &&
        !_passwordEdited &&
        _passwordController.text.isEmpty &&
        savedPassword != null) {
      _passwordController.text = savedPassword;
    }
    setState(() => _passwordVisible = !_passwordVisible);
  }

  bool _sameServerUrl(String left, String right) {
    final leftUri = Uri.tryParse(left);
    final rightUri = Uri.tryParse(right);
    if (leftUri == null || rightUri == null) return left == right;
    int effectivePort(Uri uri) => uri.hasPort
        ? uri.port
        : uri.scheme.toLowerCase() == 'http'
        ? 80
        : 443;
    String normalizedPath(Uri uri) =>
        uri.path.replaceAll(RegExp(r'^/+|/+$'), '').toLowerCase();
    return leftUri.scheme.toLowerCase() == rightUri.scheme.toLowerCase() &&
        leftUri.host.toLowerCase() == rightUri.host.toLowerCase() &&
        effectivePort(leftUri) == effectivePort(rightUri) &&
        normalizedPath(leftUri) == normalizedPath(rightUri);
  }

  void _cancelQuickConnect() {
    final cancel = _quickCancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  bool get _showQuickConnect => !_editing && _kind == ServerKind.jellyfin;

  Widget _fnosHint() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      context.l10n.text(
        '仅支持 Emby 兼容服务，默认端口 8005。请按实际映射填写端口和路径。暂不支持飞牛原生登录（5666/5667）或 fnConnect。',
      ),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _quickConnectButton() {
    final waiting = _quickCancel != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_quickCode != null) ...[
          const Text('请在已登录的 Jellyfin 客户端中打开快速连接，输入下方授权码'),
          SelectableText(
            _quickCode!,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ],
        CoveButton(
          tone: CoveButtonTone.text,
          onPressed: waiting
              ? _cancelQuickConnect
              : _busy
              ? null
              : () => _submit(quick: true),
          child: Text(waiting ? '取消快速连接' : 'Jellyfin 快速连接'),
        ),
      ],
    );
  }

  Future<void> _submit({bool quick = false, bool retry = true}) async {
    if (_busy) return;
    if (quick) {
      final port = _portController.text.trim();
      final portNumber = int.tryParse(port);
      if (_parseHostInput(_hostController.text) == null ||
          (port.isNotEmpty &&
              (portNumber == null || portNumber < 1 || portNumber > 65535))) {
        _showError('请输入有效的服务器地址和端口');
        return;
      }
      _quickCancel = Completer<void>();
    } else if (!_formKey.currentState!.validate()) {
      return;
    }
    var again = false;
    setState(() => _submitting = true);
    try {
      if (_editing) {
        final server = _editingServer ?? widget.initialServer!;
        final serverUrl = _serverUrl();
        var updated = server;
        if (widget.reauthenticate ||
            _credentialsChanged(server, serverUrl) ||
            widget.sessionController.loginExpired(server)) {
          updated = await widget.sessionController.updateCredentials(
            server,
            kind: server.kind,
            serverUrl: serverUrl,
            username: _usernameController.text,
            password: _passwordForAuthentication,
          );
        }
        await widget.sessionController.updateMetadata(
          updated,
          note: _noteController.text,
          routeName: updated.routeName,
        );
        await widget.sessionController.updateServerName(
          updated,
          _displayNameController.text,
        );
      } else {
        final server = quick
            ? await widget.sessionController.quickConnect(
                serverUrl: _serverUrl(),
                cancel: _quickCancel!,
                onCode: (code) {
                  if (mounted) setState(() => _quickCode = code);
                },
                onSaving: () {
                  if (mounted) {
                    setState(() {
                      _quickCancel = null;
                      _quickCode = null;
                    });
                  }
                },
              )
            : await widget.sessionController.login(
                kind: _kind,
                serverUrl: _serverUrl(),
                username: _usernameController.text,
                password: _passwordController.text,
              );
        if (!mounted) return;
        if (_draftManualRoutes.isNotEmpty ||
            _draftRouteOrder.isNotEmpty ||
            _draftHiddenRouteUrls.isNotEmpty) {
          await widget.sessionController.updateRoutePreferences(
            server,
            routeOrder: _draftRouteOrder,
            manualRoutes: _draftManualRoutes,
            verifiedRouteUrls: _draftVerifiedRouteUrls,
            hiddenRouteUrls: _draftHiddenRouteUrls,
          );
        }
        if (_displayNameController.text.trim().isNotEmpty) {
          await widget.sessionController.updateServerName(
            server,
            _displayNameController.text,
          );
        }
        if (_noteController.text.trim().isNotEmpty) {
          await widget.sessionController.updateMetadata(
            server,
            note: _noteController.text,
            routeName: server.routeName,
          );
        }
      }
      if (mounted) Navigator.of(context).pop();
    } on ServerAuthenticationException catch (error) {
      if (mounted &&
          retry &&
          await reviewRejectedServer(context, _serverUrl())) {
        again = true;
      } else if (mounted && _quickCancel?.isCompleted != true) {
        _showError(context.l10n.text(error.message));
      }
    } on Object {
      if (mounted &&
          retry &&
          await reviewRejectedServer(context, _serverUrl())) {
        again = true;
      } else if (mounted && _quickCancel?.isCompleted != true) {
        _showError(context.l10n.text('网络异常，无法连接服务器'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _quickCancel = null;
          _quickCode = null;
          _submitting = false;
        });
      }
    }
    if (mounted && again) await _submit(quick: quick, retry: false);
  }

  Server _draftServerForRoutes() {
    String url;
    try {
      url = _serverUrl();
    } on Object {
      final port = _portController.text.trim().isEmpty
          ? _defaultPortFor(_scheme)
          : _portController.text.trim();
      url = '$_scheme://:$port';
    }
    return Server(
      id: '__draft__',
      kind: _kind,
      url: url,
      token: '',
      userId: '',
      userName: _usernameController.text.trim(),
      deviceId: '',
      serverName: _displayNameController.text.trim().isEmpty
          ? null
          : _displayNameController.text.trim(),
      routeOrder: _draftRouteOrder,
      manualRoutes: _draftManualRoutes,
      verifiedRouteUrls: _draftVerifiedRouteUrls,
      hiddenRouteUrls: _draftHiddenRouteUrls,
    );
  }

  Future<void> _openRoutes() async {
    final server = _editingServer ?? widget.initialServer;
    if (server != null) {
      final updated = await showCoveAdaptiveSheet<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          sheet: true,
        ),
      );
      if (updated != null && mounted) setState(() => _editingServer = updated);
      return;
    }
    final draft = await showCoveAdaptiveSheet<Server>(
      context,
      builder: (_) => ServerRoutesPage(
        server: _draftServerForRoutes(),
        sessionController: widget.sessionController,
        sheet: true,
        draftMode: true,
      ),
    );
    if (draft != null && mounted) {
      setState(() {
        _draftManualRoutes = List.of(draft.manualRoutes);
        _draftRouteOrder = List.of(draft.routeOrder);
        _draftVerifiedRouteUrls = List.of(draft.verifiedRouteUrls);
        _draftHiddenRouteUrls = List.of(draft.hiddenRouteUrls);
      });
    }
  }

  Future<void> _testConnection({bool retry = true}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _testingConnection = true);
    try {
      final existing = _editingServer ?? widget.initialServer;
      final url = _serverUrl();
      await widget.sessionController.testConnection(
        existing: existing,
        kind: _kind,
        serverUrl: url,
        username: _usernameController.text,
        password: _editing
            ? _passwordForAuthentication
            : _passwordController.text,
      );
      if (!mounted) return;
      _showFeedback(context.l10n.text('连接成功'), CoveFeedbackSeverity.success);
    } on FnosNativeAddressException catch (error) {
      if (mounted) _showError(context.l10n.text(error.message));
    } on ServerAuthenticationException catch (error) {
      if (!mounted) return;
      if (retry &&
          await reviewRejectedServer(context, _serverUrl()) &&
          mounted) {
        return _testConnection(retry: false);
      }
      if (!mounted) return;
      final message = switch (error.statusCode) {
        401 => '用户名或密码错误',
        403 => '服务器拒绝访问，请检查账号权限',
        429 => '请求过于频繁，请稍后重试',
        _ => '无法连接服务器，请检查地址和网络',
      };
      _showError(context.l10n.text(message));
    } on Object {
      if (mounted &&
          retry &&
          await reviewRejectedServer(context, _serverUrl()) &&
          mounted) {
        return _testConnection(retry: false);
      }
      if (mounted) _showError(context.l10n.text('无法连接服务器，请检查地址和网络'));
    } finally {
      if (mounted) setState(() => _testingConnection = false);
    }
  }

  void _showError(String message) {
    _showFeedback(message, CoveFeedbackSeverity.error);
  }

  void _showFeedback(String message, CoveFeedbackSeverity severity) {
    showCoveFeedback(
      context,
      message,
      severity: severity,
      cupertinoTopInset:
          CoveCupertinoTokens.pageTopInset + CoveCupertinoTokens.controlSize,
    );
  }

  void _updateForm(VoidCallback change) => setState(change);
  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text?.trim() ?? '';
    if (raw.isEmpty || !mounted) {
      if (mounted) {
        _showFeedback(context.l10n.text('剪贴板为空'), CoveFeedbackSeverity.info);
      }
      return;
    }
    final normalized = raw.contains('://') ? raw : '$_scheme://$raw';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      _showError(context.l10n.text('未识别到有效的服务器地址'));
      return;
    }
    setState(() {
      _scheme = uri.scheme == 'http' ? 'http' : 'https';
      _hostController.text = uri.host;
      _hostInputLength = uri.host.length;
      _portController.text = _pastedPort(uri, normalized);
      _pathController.text = uri.path.replaceAll(RegExp(r'^/+|/+$'), '');
      if (uri.userInfo.isNotEmpty) {
        final parts = uri.userInfo.split(':');
        if (parts.isNotEmpty && parts.first.isNotEmpty) {
          _usernameController.text = Uri.decodeComponent(parts.first);
        }
        if (parts.length > 1) {
          _passwordController.text = Uri.decodeComponent(
            parts.sublist(1).join(':'),
          );
          _passwordEdited = true;
        }
      }
    });
    _showFeedback(
      context.l10n.text('已从剪贴板识别服务器信息'),
      CoveFeedbackSeverity.success,
    );
  }

  Future<void> _submitCupertino() async {
    final text = context.l10n;
    final host = _hostController.text.trim();
    if (host.isEmpty) {
      _showError(text.text('请输入服务器地址'));
      return;
    }
    if (_parseHostInput(host) == null) {
      _showError(text.text('请输入有效的服务器地址'));
      return;
    }
    final portText = _portController.text.trim();
    if (portText.isNotEmpty) {
      final port = int.tryParse(portText);
      if (port == null || port < 1 || port > 65535) {
        _showError(text.text('请输入有效端口'));
        return;
      }
    }
    if (_usernameController.text.trim().isEmpty) {
      _showError(text.text('请输入用户名'));
      return;
    }
    await _submit();
  }

  @override
  Widget build(BuildContext context) {
    if (_kind == ServerKind.plex && widget.windowsDialog) {
      return _desktopDialog(
        title: '连接 Plex',
        body: PlexLogin(
          session: widget.sessionController,
          existing: widget.initialServer,
          page: false,
          dialog: false,
        ),
      );
    }
    if (_kind == ServerKind.plex) {
      return PlexLogin(
        session: widget.sessionController,
        existing: widget.initialServer,
        page: _usesCupertinoPage,
        dialog: widget.windowsDialog,
      );
    }
    final text = context.l10n;
    final title = _editing ? text.text('编辑服务器') : text.text('添加服务器');
    if (_usesCupertinoPage) return _buildCupertinoPage(context);
    if (widget.cupertinoSheet) return _buildCupertinoSheet(context, title);
    final hostField = CoveTextFormField(
      controller: _hostController,
      focusNode: _hostFocus,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enabled: !_busy,
      onChanged: _handleHostChanged,
      label: text.text('服务器地址'),
      placeholder: 'emby.example.com',
      onSubmitted: (_) => _usernameFocus.requestFocus(),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return text.text('请输入服务器地址');
        }
        return _parseHostInput(value) == null ? text.text('请输入有效的服务器地址') : null;
      },
    );
    final schemeField = CoveChoiceFormField<String>(
      value: _scheme,
      label: text.text('协议'),
      items: const [
        CoveChoiceItem(value: 'https', label: 'HTTPS'),
        CoveChoiceItem(value: 'http', label: 'HTTP'),
      ],
      enabled: !_busy,
      onChanged: _setScheme,
    );
    final portField = CoveTextFormField(
      controller: _portController,
      keyboardType: TextInputType.number,
      enabled: !_busy,
      label: text.text('端口'),
      placeholder: _kind == ServerKind.fnos
          ? '8005'
          : '${_defaultPortFor(_scheme)}',
      validator: (value) {
        if (value == null || value.trim().isEmpty) return null;
        final port = int.tryParse(value.trim());
        return port == null || port < 1 || port > 65535
            ? text.text('请输入有效端口')
            : null;
      },
    );
    final pathField = CoveTextFormField(
      controller: _pathController,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('路径（可选）'),
      placeholder: 'emby',
    );
    final displayNameField = CoveTextFormField(
      controller: _displayNameController,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('显示名称（可选）'),
      maxLength: 48,
    );
    final usernameField = CoveTextFormField(
      controller: _usernameController,
      focusNode: _usernameFocus,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('用户名'),
      onSubmitted: (_) => _passwordFocus.requestFocus(),
      validator: (value) =>
          value == null || value.trim().isEmpty ? text.text('请输入用户名') : null,
    );
    final passwordField = CoveTextFormField(
      controller: _passwordController,
      focusNode: _passwordFocus,
      textInputAction: TextInputAction.done,
      obscureText: !_passwordVisible,
      enableSuggestions: false,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('密码'),
      placeholder: _passwordController.text.isEmpty ? _savedPasswordMask : null,
      suffix: CoveIconButton(
        onPressed: _busy ? null : _togglePasswordVisibility,
        tooltip: _passwordVisible ? '隐藏密码' : '显示密码',
        icon: Icon(
          _passwordVisible
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
      ),
      onChanged: (_) {
        if (!_passwordEdited) setState(() => _passwordEdited = true);
      },
      onSubmitted: (_) => _busy ? null : _submit(),
    );

    if (widget.windowsDialog) {
      return _desktopDialog(
        title: title,
        body: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _group([displayNameField]),
              if (_kind == ServerKind.fnos) _fnosHint(),
              _group([
                Row(
                  spacing: 6,
                  children: [
                    const Text('协议'),
                    for (final protocol in ['https', 'http'])
                      CoveDesktopPill(
                        selected: protocol == _scheme,
                        onPressed: _busy ? null : () => _setScheme(protocol),
                        child: Text(protocol.toUpperCase()),
                      ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Expanded(child: hostField),
                    SizedBox(width: 82, child: portField),
                    SizedBox(width: 108, child: pathField),
                  ],
                ),
              ]),
              _group([
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Expanded(child: usernameField),
                    Expanded(child: passwordField),
                  ],
                ),
                if (_showQuickConnect) _quickConnectButton(),
              ]),
              if (widget.preferences case final prefs?)
                _DesktopServerProxy(preferences: prefs),
            ],
          ),
        ),
      );
    }
    final form = Form(
      key: _formKey,
      child: ListView(
        shrinkWrap: widget.embedded,
        children: [
          if (widget.embedded) ...[
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 20),
          ],
          if (_kind == ServerKind.fnos) _fnosHint(),
          hostField,
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: schemeField),
              const SizedBox(width: 12),
              Expanded(child: portField),
            ],
          ),
          const SizedBox(height: 14),
          pathField,
          const SizedBox(height: 14),
          displayNameField,
          const SizedBox(height: 14),
          usernameField,
          const SizedBox(height: 14),
          passwordField,
          if (_showQuickConnect) _quickConnectButton(),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              CoveButton(
                tone: CoveButtonTone.text,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(text.text('取消')),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _busy ? null : _submit,
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(text.text('连接')),
              ),
            ],
          ),
        ],
      ),
    );
    if (widget.embedded) return form;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino) {
      return CovePageScaffold(
        title: title,
        body: SafeArea(
          child: Padding(padding: const EdgeInsets.all(24), child: form),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Padding(padding: const EdgeInsets.all(24), child: form),
      ),
    );
  }
}
