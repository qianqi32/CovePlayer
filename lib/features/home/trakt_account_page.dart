import 'dart:async';
import 'service_application_settings.dart';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/trakt/trakt_service.dart';
import 'cupertino_home_components.dart';

class TraktAccountPage extends StatefulWidget {
  const TraktAccountPage({super.key, required this.trakt});

  final TraktService trakt;

  @override
  State<TraktAccountPage> createState() => _TraktAccountPageState();
}

class _TraktAccountPageState extends State<TraktAccountPage> {
  TraktDeviceCode? _device;
  bool _busy = false;
  String? _error;
  int _pollGeneration = 0;

  String get _name => widget.trakt.displayName;

  bool get _usesDeviceCode => kIsWeb;

  @override
  void initState() {
    super.initState();
    widget.trakt.addListener(_changed);
    unawaited(
      widget.trakt.load().catchError((Object error) {
        if (mounted) setState(() => _error = '$error');
      }),
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _showOperationError(String message) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      showCoveFeedback(context, message, severity: CoveFeedbackSeverity.error);
    } else {
      setState(() => _error = message);
    }
  }

  Future<void> _connect() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_usesDeviceCode) {
        await _connectWithDeviceCode();
      } else {
        await _connectWithBrowser();
      }
    } on Object catch (error) {
      if (mounted) _showOperationError('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectWithDeviceCode() async {
    final device = await widget.trakt.requestDeviceCode();
    if (!mounted) return;
    final generation = ++_pollGeneration;
    setState(() => _device = device);
    await _launchAuthorization(device);
    final expiry = DateTime.now().add(device.expiresIn);
    var interval = device.interval;
    while (mounted &&
        generation == _pollGeneration &&
        DateTime.now().isBefore(expiry)) {
      await Future<void>.delayed(interval);
      if (!mounted || generation != _pollGeneration) return;
      try {
        if (await widget.trakt.pollDeviceCode(device.code)) {
          if (mounted) {
            setState(() => _device = null);
            showCoveFeedback(
              context,
              '$_name 已连接',
              severity: CoveFeedbackSeverity.success,
            );
          }
          return;
        }
      } on StateError catch (error) {
        if (error.toString().contains('429')) {
          interval += const Duration(seconds: 5);
          continue;
        }
        rethrow;
      }
    }
    if (mounted && generation == _pollGeneration) {
      setState(() => _device = null);
      _showOperationError('授权码已过期，请重新连接');
    }
  }

  Future<void> _connectWithBrowser() async {
    final codeVerifier = _randomUrlSafe(64);
    final state = _randomUrlSafe(32);
    final authorizationUrl = Uri.https(
      widget.trakt.options.authBase
          .replaceFirst('https://', '')
          .replaceFirst(RegExp(r'/.*$'), ''),
      '/oauth/authorize',
      {
      'response_type': 'code',
      'client_id': widget.trakt.clientId,
      'redirect_uri': widget.trakt.options.redirectUri,
      'state': state,
      'scope': 'public offline_access',
      'prompt': 'login',
      'code_challenge': _codeChallenge(codeVerifier),
      'code_challenge_method': 'S256',
      },
    );
    final callback = await FlutterWebAuth2.authenticate(
      url: authorizationUrl.toString(),
      callbackUrlScheme: widget.trakt.options.callbackScheme,
    );
    final callbackUri = Uri.parse(callback);
    if (callbackUri.scheme != widget.trakt.options.callbackScheme ||
        callbackUri.toString().split('?').first !=
            widget.trakt.options.redirectUri) {
      throw StateError('$_name 授权回调地址无效，请重试');
    }
    if (callbackUri.queryParameters['state'] != state) {
      throw StateError('$_name 授权状态校验失败，请重试');
    }
    final error = callbackUri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      final description = callbackUri.queryParameters['error_description'];
      throw StateError(
        description == null || description.isEmpty
            ? '$_name 授权失败：$error'
            : '$_name 授权失败：$description',
      );
    }
    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw StateError('$_name 未返回授权码，请重试');
    }
    await widget.trakt.exchangeAuthorizationCode(
      code: code,
      codeVerifier: codeVerifier,
    );
    if (mounted) {
      showCoveFeedback(
        context,
        '$_name 已连接',
        severity: CoveFeedbackSeverity.success,
      );
    }
  }

  String _randomUrlSafe(int byteLength) {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(byteLength, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  String _codeChallenge(String codeVerifier) =>
      base64UrlEncode(sha256.convert(ascii.encode(codeVerifier)).bytes)
          .replaceAll('=', '');

  String get _authorizationTitle =>
      _device != null || _busy ? '等待 $_name 授权' : '连接到 $_name';

  String get _authorizationDescription {
    final device = _device;
    if (device != null) {
      return '授权码 ${device.userCode}，点按可重新打开授权页';
    }
    if (_busy && !_usesDeviceCode) return '已打开浏览器，等待授权返回';
    return _usesDeviceCode ? '打开 $_name 授权页面' : '在浏览器中完成账户授权';
  }

  Future<void> _launchAuthorization(TraktDeviceCode device) async {
    if (!await launchUrl(
      Uri.parse(device.url),
      mode: LaunchMode.externalApplication,
    )) {
      throw StateError('无法打开 $_name 授权页面');
    }
  }

  Future<void> _reopenAuthorization() async {
    final device = _device;
    if (device == null) return;
    try {
      await _launchAuthorization(device);
    } on Object catch (error) {
      if (mounted) _showOperationError('$error');
    }
  }

  Widget get _application => ServiceApplicationSettings(
    name: _name,
    credentials: widget.trakt.credentials,
    builtIn: widget.trakt.isDuckLog ? widget.trakt.options.clientId.isNotEmpty : widget.trakt.defaults.hasTraktCredentials,
    busy: _busy,
    requiresSecret: !widget.trakt.isDuckLog,
    redirect: widget.trakt.options.redirectUri,
    registration: widget.trakt.isDuckLog ? null : 'https://trakt.tv/oauth/applications',
    change: (id, secret, active) async {
      if (widget.trakt.connected && (active || widget.trakt.credentials.active)) {
        final confirmed = await showCoveConfirmationDialog(
          context,
          title: '更换 $_name 应用？',
          message: '更换后需要重新登录，待同步的已看记录会清除，关注的剧集保留。',
          confirmLabel: '继续',
          icon: Icons.swap_horiz,
        );
        if (!mounted || !confirmed) return;
      }
      await _perform(() => widget.trakt.changeApplication(id, secret, active));
    },
  );

  Future<void> _perform(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) _showOperationError('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: '注销 $_name？',
      message: '本机令牌和待同步的已看记录将被清除；关注的剧集保留。',
      confirmLabel: '注销',
      icon: Icons.logout_outlined,
    );
    if (confirmed && mounted) await _perform(widget.trakt.disconnect);
  }

  @override
  void dispose() {
    _pollGeneration++;
    widget.trakt.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
      ? _buildCupertino(context)
      : _buildMaterial(context);

  Widget _buildCupertino(BuildContext context) => CoveSettingsIconScope(
    child: CoveCupertinoPage(
      title: '$_name 同步',
      role: CoveCupertinoPageRole.standard,
      children: [_application, ..._cupertinoSections()],
    ),
  );

  List<Widget> _cupertinoSections() {
    if (!widget.trakt.hasCredentials) {
      return [
        const CoveCupertinoSectionTitle('账户'),
        CoveCupertinoGroup(
          children: [
            CoveSettingsTile(
              icon: CupertinoIcons.exclamationmark_circle,
              title: '当前构建未配置 $_name',
              description: '请在构建配置中填写 $_name 客户端信息',
            ),
          ],
        ),
      ];
    }
    if (!widget.trakt.connected) {
      return [
        const CoveCupertinoSectionTitle('账户'),
        CoveCupertinoGroup(
          children: [
            CoveSettingsTile(
              icon: CupertinoIcons.link,
              title: _authorizationTitle,
              description: _authorizationDescription,
              trailing: _busy
                  ? const CupertinoActivityIndicator(radius: 10)
                  : null,
              onTap: _device == null ? _connect : _reopenAuthorization,
            ),
          ],
        ),
        if (_error != null) ..._cupertinoError(),
      ];
    }
    return [
      const CoveCupertinoSectionTitle('同步'),
      CoveCupertinoGroup(
        dividerInset: CoveCupertinoLayout.usesAndroidStyle(context) ? 14 : 64,
        children: [
          CoveSettingsSwitchTile(
            icon: CupertinoIcons.play_circle,
            title: '播放时同步进度',
            description: '播放、暂停和离开时同步当前进度到 $_name',
            value: widget.trakt.playbackSyncEnabled,
            enabled: !_busy,
            onChanged: (value) =>
                _perform(() => widget.trakt.setPlaybackSyncEnabled(value)),
          ),
          CoveSettingsSwitchTile(
            icon: CupertinoIcons.check_mark_circled,
            title: '同步已看电影和剧集',
            description: '达到已观看阈值时将电影和单集同步到 $_name',
            value: widget.trakt.syncEnabled,
            enabled: !_busy,
            onChanged: (value) =>
                _perform(() => widget.trakt.setSyncEnabled(value)),
          ),
          CoveSettingsChoiceTile<int>(
            icon: CupertinoIcons.percent,
            title: '标记已观看阈值',
            description: '播放达到该比例后同步为已观看',
            value: widget.trakt.watchedThresholdPercent,
            choices: _watchedThresholdChoices,
            onSelected: (value) =>
                _perform(() => widget.trakt.setWatchedThresholdPercent(value)),
          ),
          if (widget.trakt.pendingCount > 0)
            CoveSettingsTile(
              icon: CupertinoIcons.refresh,
              title: '重试待同步记录',
              description:
                  '${widget.trakt.pendingCount} 条待同步${widget.trakt.syncError == null ? '' : ' · ${widget.trakt.syncError}'}',
              enabled: !_busy && widget.trakt.syncEnabled,
              onTap: () => _perform(widget.trakt.retryPending),
            ),
          if (widget.trakt.pendingCount == 0 && widget.trakt.syncError != null)
            CoveSettingsTile(
              icon: CupertinoIcons.exclamationmark_circle,
              title: '最近一次同步未完成',
              description: widget.trakt.syncError,
            ),
        ],
      ),
      const CoveCupertinoSectionTitle('账户'),
      CoveCupertinoGroup(
        children: [
          CoveSettingsTile(
            icon: CupertinoIcons.square_arrow_right,
            title: '$_name 授权',
            description: '已授权，点按注销后可重新授权',
            enabled: !_busy,
            onTap: _disconnect,
          ),
        ],
      ),
      if (_error != null) ..._cupertinoError(),
    ];
  }

  List<Widget> _cupertinoError() => [
    const CoveCupertinoSectionTitle('状态'),
    CoveCupertinoGroup(
      children: [
        CoveSettingsTile(
          icon: CupertinoIcons.exclamationmark_circle,
          title: '操作未完成',
          description: _error,
        ),
      ],
    ),
  ];

  Widget _buildMaterial(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('$_name 同步')),
    body: ListView(
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      children: [_application, ..._materialSections()],
    ),
  );

  List<Widget> _materialSections() {
    if (!widget.trakt.hasCredentials) {
      return [
        CoveSettingsSection(
          title: '账户',
          children: [
            CoveSettingsTile(
              icon: Icons.error_outline,
              title: '当前构建未配置 $_name',
              description: '请在构建配置中填写 $_name 客户端信息',
            ),
          ],
        ),
      ];
    }
    if (!widget.trakt.connected) {
      return [
        CoveSettingsSection(
          title: '账户',
          children: [
            CoveSettingsTile(
              icon: Icons.login_outlined,
              title: _authorizationTitle,
              description: _authorizationDescription,
              trailing: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _device == null ? _connect : _reopenAuthorization,
            ),
          ],
        ),
        if (_error != null) _materialError(),
      ];
    }
    return [
      CoveSettingsSection(
        title: '同步',
        children: [
          CoveSettingsSwitchTile(
            icon: Icons.play_circle_outline,
            title: '播放时同步进度',
            description: '播放、暂停和离开时同步当前进度到 $_name',
            value: widget.trakt.playbackSyncEnabled,
            enabled: !_busy,
            onChanged: (value) =>
                _perform(() => widget.trakt.setPlaybackSyncEnabled(value)),
          ),
          CoveSettingsSwitchTile(
            icon: Icons.playlist_add_check_outlined,
            title: '同步已看电影和剧集',
            description: '达到已观看阈值时将电影和单集同步到 $_name',
            value: widget.trakt.syncEnabled,
            enabled: !_busy,
            onChanged: (value) =>
                _perform(() => widget.trakt.setSyncEnabled(value)),
          ),
          CoveSettingsChoiceTile<int>(
            icon: Icons.percent_outlined,
            title: '标记已观看阈值',
            description: '播放达到该比例后同步为已观看',
            value: widget.trakt.watchedThresholdPercent,
            choices: _watchedThresholdChoices,
            onSelected: (value) =>
                _perform(() => widget.trakt.setWatchedThresholdPercent(value)),
          ),
          if (widget.trakt.pendingCount > 0)
            CoveSettingsTile(
              icon: Icons.refresh_outlined,
              title: '重试待同步记录',
              description:
                  '${widget.trakt.pendingCount} 条待同步${widget.trakt.syncError == null ? '' : ' · ${widget.trakt.syncError}'}',
              enabled: !_busy && widget.trakt.syncEnabled,
              onTap: () => _perform(widget.trakt.retryPending),
            ),
          if (widget.trakt.pendingCount == 0 && widget.trakt.syncError != null)
            CoveSettingsTile(
              icon: Icons.error_outline,
              title: '最近一次同步未完成',
              description: widget.trakt.syncError,
            ),
        ],
      ),
      CoveSettingsSection(
        title: '账户',
        children: [
          CoveSettingsTile(
            icon: Icons.logout_outlined,
            title: '$_name 授权',
            description: '已授权，点按注销后可重新授权',
            enabled: !_busy,
            onTap: _disconnect,
          ),
        ],
      ),
      if (_error != null) _materialError(),
    ];
  }

  Widget _materialError() => CoveSettingsSection(
    title: '状态',
    children: [
      CoveSettingsTile(
        icon: Icons.error_outline,
        title: '操作未完成',
        description: _error,
      ),
    ],
  );

  static const _watchedThresholdChoices = [
    CoveSettingsChoice(value: 70, label: '70%'),
    CoveSettingsChoice(value: 80, label: '80%'),
    CoveSettingsChoice(value: 85, label: '85%'),
    CoveSettingsChoice(value: 90, label: '90%'),
    CoveSettingsChoice(value: 95, label: '95%'),
    CoveSettingsChoice(value: 100, label: '100%'),
  ];
}
