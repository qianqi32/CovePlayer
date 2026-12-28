import '../../app/cove_localizations.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/simkl/simkl_service.dart';
import 'cupertino_home_components.dart';

class SimklAccountPage extends StatefulWidget {
  const SimklAccountPage({super.key, required this.simkl});

  final SimklService simkl;

  @override
  State<SimklAccountPage> createState() => _SimklAccountPageState();
}

class _SimklAccountPageState extends State<SimklAccountPage> {
  bool _busy = false;
  String? _error;
  (String, Uri)? _device;
  bool _cancelled = false;

  Future<void> _connectDevice() => _perform(() async {
    _cancelled = false;
    try {
      await widget.simkl.authorizeDevice(
        onCode: (code, uri) => setState(() => _device = (code, uri)),
        cancelled: () => !mounted || _cancelled,
      );
    } finally {
      _device = null;
    }
  });

  bool get _canAuthorize =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  void initState() {
    super.initState();
    widget.simkl.addListener(_changed);
    unawaited(
      widget.simkl.load().catchError((Object error) {
        if (mounted) setState(() => _error = '$error');
      }),
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) {
        if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
          showCoveFeedback(
            context,
            '$error',
            severity: CoveFeedbackSeverity.error,
          );
        } else {
          setState(() => _error = '$error');
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect() => _perform(() async {
    final verifier = _randomUrlSafe(64);
    final state = _randomUrlSafe(32);
    final challenge = base64UrlEncode(
      sha256.convert(ascii.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final authorization = Uri.https('simkl.com', '/oauth2/authorize', {
      'response_type': 'code',
      'client_id': widget.simkl.config.simklClientId,
      'redirect_uri': SimklService.redirectUri,
      'scope': 'media:read media:write',
      'state': state,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
    });
    final result = await FlutterWebAuth2.authenticate(
      url: authorization.toString(),
      callbackUrlScheme: SimklService.callbackScheme,
    );
    final callback = Uri.parse(result);
    final expected = Uri.parse(SimklService.redirectUri);
    final params = callback.queryParametersAll;
    if (callback.scheme != expected.scheme ||
        callback.host != expected.host ||
        callback.path != expected.path ||
        callback.hasPort ||
        callback.userInfo.isNotEmpty ||
        callback.fragment.isNotEmpty ||
        params['state']?.length != 1 ||
        params['state']!.single != state ||
        params['iss']?.length != 1 ||
        params['iss']!.single != 'https://simkl.com') {
      throw const SimklException('Simkl 授权回调校验失败，请重试');
    }
    if (params['error']?.isNotEmpty == true) {
      throw const SimklException('Simkl 授权未完成，请重试');
    }
    if (params['code']?.length != 1 || params['code']!.single.isEmpty) {
      throw const SimklException('Simkl 未返回授权码，请重试');
    }
    await widget.simkl.exchangeAuthorizationCode(
      code: params['code']!.single,
      codeVerifier: verifier,
    );
    if (mounted) {
      showCoveFeedback(
        context,
        'Simkl 已连接',
        severity: CoveFeedbackSeverity.success,
      );
    }
  });

  String _randomUrlSafe(int byteLength) {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(byteLength, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  Future<void> _disconnect() async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: '断开 Simkl？',
      message: '将撤销此设备的授权，并关闭播放进度同步。',
      confirmLabel: '断开',
      icon: Icons.logout_outlined,
    );
    if (confirmed && mounted) await _perform(widget.simkl.disconnect);
  }

  @override
  void dispose() {
    widget.simkl.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final sections = _sections(cupertino);
    if (cupertino) {
      return CoveCupertinoPage(
        title: 'Simkl 同步',
        role: CoveCupertinoPageRole.standard,
        children: sections,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Simkl 同步')),
      body: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: sections,
      ),
    );
  }

  List<Widget> _deviceTiles() {
    final account = <Widget>[];
    if (_device case (final code, final uri)) {
      account.addAll([
        CoveSettingsTile(
          icon: Icons.copy,
          title: '复制设备码 · $code',
          description: uri.toString(),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) showCoveFeedback(context, '已复制设备码');
          },
        ),
        CoveSettingsTile(
          icon: Icons.open_in_browser,
          title: '打开 Simkl 激活页',
          onTap: () async {
            if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
                mounted) {
              setState(() => _error = '无法打开激活页，请在浏览器中手动访问');
            }
          },
        ),
        CoveSettingsTile(
          icon: Icons.cancel_outlined,
          title: '取消设备授权',
          onTap: () => setState(() {
            _cancelled = true;
            _device = null;
          }),
        ),
      ]);
    } else {
      account.add(
        CoveSettingsTile(
          icon: Icons.devices,
          title: '设备码授权登录',
          enabled: !_busy,
          onTap: _connectDevice,
        ),
      );
    }
    return account;
  }

  List<Widget> _sections(bool cupertino) {
    Widget section(String title, List<Widget> children) => cupertino
        ? CoveCupertinoFormSection(title: title, children: children)
        : CoveSettingsSection(title: title, children: children);
    final statusIcon = cupertino
        ? CupertinoIcons.exclamationmark_circle
        : Icons.error_outline;
    final account = <Widget>[];
    if (!widget.simkl.config.hasSimklClientId) {
      account.add(
        CoveSettingsTile(
          icon: statusIcon,
          title: '当前构建未配置 Simkl',
          description: '请在本地构建配置中填写 Cove 的 Simkl 应用 ID',
        ),
      );
    } else if (!widget.simkl.connected) {
      account.add(
        CoveSettingsTile(
          icon: cupertino ? CupertinoIcons.link : Icons.login_outlined,
          title: _busy ? '等待 Simkl 授权' : '连接到 Simkl',
          description: _canAuthorize ? '在浏览器中授权读取和写入播放记录' : '此设备暂不支持 Simkl 授权',
          enabled: !_busy && _canAuthorize,
          onTap: _connect,
        ),
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        account.addAll(_deviceTiles());
      }
    } else {
      account.add(
        cupertino
            ? CoveCupertinoFormAction(
                '断开 Simkl 连接',
                destructive: true,
                onPressed: _busy ? null : _disconnect,
              )
            : CoveSettingsTile(
                icon: Icons.logout_outlined,
                title: 'Simkl 授权',
                description: '已授权，点按断开连接',
                enabled: !_busy,
                onTap: _disconnect,
              ),
      );
    }
    return [
      if (widget.simkl.connected)
        section('同步', [
          CoveSettingsSwitchTile(
            icon: cupertino
                ? CupertinoIcons.play_circle
                : Icons.play_circle_outline,
            title: '播放时同步进度',
            description: widget.simkl.hasWriteScope
                ? '开始、暂停和结束时同步电影与剧集进度'
                : '当前授权缺少写入权限，请断开后重新授权',
            value: widget.simkl.playbackSyncEnabled,
            enabled: !_busy && widget.simkl.hasWriteScope,
            onChanged: (value) =>
                _perform(() => widget.simkl.setPlaybackSyncEnabled(value)),
          ),
          if (widget.simkl.pendingCount > 0)
            CoveSettingsTile(
              icon: statusIcon,
              title: context.l10n.text('等待同步'),
              description:
                  '${widget.simkl.pendingCount} · ${context.l10n.text('重试')}',
              onTap: () => _perform(widget.simkl.retryPending),
            ),
          if (widget.simkl.syncError != null)
            CoveSettingsTile(
              icon: statusIcon,
              title: '最近一次同步未完成',
              description: widget.simkl.syncError,
            ),
        ]),
      section('账户', account),
      if (_error != null)
        section('状态', [
          CoveSettingsTile(
            icon: statusIcon,
            title: '操作未完成',
            description: _error,
          ),
        ]),
    ];
  }
}
