import '../../app/cove_cupertino_design.dart';

import 'package:flutter/cupertino.dart' as cu;
import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../home/watching_page.dart';
import 'server.dart';
import 'server_library_configuration_page.dart';
import 'server_library_statistics_page.dart';
import 'server_routes_page.dart';
import 'session_controller.dart';

/// Keeps server-scoped actions together without duplicating global settings.
class ServerConfigurationPage extends StatefulWidget {
  const ServerConfigurationPage({
    super.key,
    required this.server,
    required this.sessionController,
    required this.preferences,
  });

  final Server server;
  final SessionController sessionController;
  final AppPreferences preferences;

  @override
  State<ServerConfigurationPage> createState() =>
      _ServerConfigurationPageState();
}

class _ServerConfigurationPageState extends State<ServerConfigurationPage> {
  late Server _server;

  @override
  void initState() {
    super.initState();
    _server = widget.server;
  }

  Future<void> _retention() async {
    final days = await chooseRetentionDays(context, _server);
    if (!mounted || days == null) return;
    await widget.sessionController.setKeepAliveDays(_server, days);
    if (mounted) {
      setState(() => _server = _server.copyWith(keepAliveDays: days));
    }
  }

  Future<void> _openRoutes() async {
    final updated =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
        ? await showCoveAdaptiveSheet<Server>(
            context,
            builder: (_) => ServerRoutesPage(
              server: _server,
              sessionController: widget.sessionController,
              sheet: true,
            ),
          )
        : await Navigator.of(context).push<Server>(
            CoveRoute<Server>(
              preference: widget.preferences.motionPreference,
              pageTransition: widget.preferences.pageTransition,
              builder: (_) => ServerRoutesPage(
                server: _server,
                sessionController: widget.sessionController,
              ),
            ),
          );
    if (updated != null && mounted) setState(() => _server = updated);
  }

  Future<void> _openLibraries() => Navigator.of(context).push(
    CoveRoute<void>(
      preference: widget.preferences.motionPreference,
      pageTransition: widget.preferences.pageTransition,
      builder: (_) => ServerLibraryConfigurationPage(
        server: _server,
        sessionController: widget.sessionController,
      ),
    ),
  );

  Future<void> _openHistory() => Navigator.of(context).push(
    CoveRoute<void>(
      preference: widget.preferences.motionPreference,
      pageTransition: widget.preferences.pageTransition,
      builder: (_) => WatchingPage(
        server: _server,
        initialSection: WatchingSection.history,
      ),
    ),
  );

  Future<void> _openStatistics() =>
      showServerLibraryStatisticsDialog(context, _server);

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('服务器配置'),
    showCupertinoLeadingIcons: true,
    children: [
      CoveSettingsSection(
        children: [
          if (_server.kind == ServerKind.emby ||
              _server.kind == ServerKind.jellyfin)
            CoveSettingsTile(
              icon: Icons.event_repeat,
              title: '保号周期',
              value: (_server.keepAliveDays ?? 0) > 0
                  ? '${_server.keepAliveDays} 天'
                  : '无需保号',
              onTap: _retention,
            ),
          CoveSettingsTile(
            icon: Icons.link_rounded,
            title: context.l10n.text('STRM 直链播放'),
            value: context.l10n.text('自动检测'),
          ),
          CoveSettingsTile(
            icon: Icons.video_library_outlined,
            title: context.l10n.text('媒体库'),
            onTap: _openLibraries,
          ),
          CoveSettingsTile(
            icon: Icons.route_outlined,
            title: context.l10n.text('服务器线路'),
            value: _server.kind.hasRoutes
                ? _server.routeName
                : context.l10n.text('仅 Emby 和 Plex'),
            enabled: _server.kind.hasRoutes,
            onTap: _server.kind.hasRoutes ? _openRoutes : null,
          ),
          CoveSettingsTile(
            icon: Icons.history_rounded,
            title: context.l10n.text('观看记录'),
            onTap: _openHistory,
          ),
          CoveSettingsTile(
            icon: Icons.query_stats_rounded,
            title: context.l10n.text('媒体库统计'),
            onTap: _openStatistics,
          ),
        ],
      ),
    ],
  );
}

Future<int?> chooseRetentionDays(BuildContext context, Server server) async {
  final days = await showCoveChoiceDialog<int>(
    context,
    title: '保号周期',
    value: server.keepAliveDays ?? 0,
    choices: [
      for (final n in {0, 7, 14, 30, ?server.keepAliveDays})
        CoveChoiceOption(value: n, label: n == 0 ? '无需保号' : '$n 天'),
      const CoveChoiceOption(value: -1, label: '自定义天数'),
    ],
  );
  if (!context.mounted || days != -1) return days;
  int? custom;
  return showCoveAdaptiveSheet<int>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CoveModalHeader(title: '自定义保号周期'),
              CoveCupertinoFormSection(
                children: [
                  CoveCupertinoInsetFieldRow(
                    label: '保号天数',
                    child: cu.CupertinoTextField(
                      decoration: null,
                      placeholderStyle:
                          CoveCupertinoInsetFieldRow.placeholderStyle(ctx),
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      placeholder: '输入正整数天数',
                      onChanged: (value) =>
                          update(() => custom = int.tryParse(value)),
                      onSubmitted: (_) {
                        if ((custom ?? 0) > 0) Navigator.pop(ctx, custom);
                      },
                    ),
                  ),
                  CoveCupertinoFormAction(
                    '确定',
                    onPressed: (custom ?? 0) > 0
                        ? () => Navigator.pop(ctx, custom)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
