import 'dart:io';

import '../../app/cove_fluent.dart';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_modal.dart';
import '../storage/app_data_directory.dart';
import '../storage/app_preferences.dart';
import 'apk_update_downloader.dart';
import 'release_update_checker.dart';
import 'windows_update_downloader.dart';

Future<void> showUpdateSheet(
  BuildContext context,
  ReleaseUpdateCheck result,
  AppPreferences? preferences,
) => Platform.isWindows
    ? showCoveDialog<void>(
        context,
        builder: (_) => _UpdateSheet(result, preferences),
      )
    : showCoveAdaptiveSheet<void>(
        context,
        builder: (_) => _UpdateSheet(result, preferences),
      );

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet(this.result, this.preferences);
  final ReleaseUpdateCheck result;
  final AppPreferences? preferences;
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  UpdateDownloader? task;
  int received = 0;
  String? file, message;
  bool busy = false;
  @override
  void dispose() {
    task?.cancel();
    super.dispose();
  }

  Future<void> install() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
      received = 0;
    });
    try {
      final info = await deviceInfo();
      if (!mounted) return;
      if (file == null) {
        final download = ApkUpdateDownloader();
        setState(() => task = download);
        file = await download.download(
          asset: widget.result.apk!,
          cache: Directory(info['cacheDir']),
          version: widget.result.latestVersion!,
          progress: (n, total) {
            if (mounted) setState(() => received = n);
          },
        );
        if (!mounted || task == null) return;
        task = null;
      }
      if (info['canRequestPackageInstalls'] != true) {
        message = '请允许安装此来源的应用，返回后点击「立即安装」。';
        await apkChannel.invokeMethod('openUnknownSourcesSettings');
      } else {
        await apkChannel.invokeMethod('installApk', {'fileName': file});
      }
    } on PlatformException catch (e) {
      file = null;
      message = switch (e.code) {
        'install_launch_failed' => '无法打开系统设置或安装器，请重试或前往发布页',
        'signature_mismatch' => '当前版本与官方发布版签名不一致，无法直接覆盖安装，请先备份数据后前往发布页手动安装',
        'version_downgrade' => '安装包构建号不高于当前版本，无法覆盖安装',
        'package_mismatch' => '安装包与当前应用不匹配',
        _ => '安装包无效或无法打开安装器',
      };
    } catch (e) {
      if (task != null) {
        message = e is HttpException ? e.message : '下载失败，请重试或前往发布页';
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          task = null;
        });
      }
    }
  }

  Future<void> _windowsAction(WindowsAsset asset) async {
    if (busy) return;
    final download = WindowsUpdateDownloader();
    final launch = file != null;
    setState(() {
      busy = true;
      task = download;
      received = 0;
      message = null;
    });
    try {
      final root = await AppDataDirectory.shared.root();
      if (!mounted || task == null) {
        download.close();
        return;
      }
      // 启动前重新校验磁盘文件，避免使用已经被替换的缓存。
      final target = await download.download(
        asset: asset,
        cache: root.cacheDirectory,
        progress: (n, _) {
          if (mounted && task != null) setState(() => received = n);
        },
      );
      if (!mounted || task == null) return;
      file = target.path;
      if (launch) {
        await WindowsUpdateDownloader.open(target, asset);
        message = asset.portable ? '请退出当前窗口后自行解压更新包。' : '安装程序已启动，请退出当前窗口以完成更新。';
      } else {
        message = '更新包已通过 SHA-256 校验';
      }
    } on Object catch (error) {
      if (task != null) {
        message = error is HttpException
            ? error.message
            : error is ProcessException
            ? '无法打开更新包，请重试'
            : '更新包下载或校验失败，请重试';
      }
    } finally {
      download.close();
      if (mounted) {
        setState(() {
          task = null;
          busy = false;
        });
      }
    }
  }

  Widget _windowsDialog() {
    final result = widget.result, prefs = widget.preferences;
    final asset = result.windows;
    return CoveDesktopDialog(
      title: Text(
        '发现${result.isPrerelease ? '尝鲜版' : '正式版'} ${result.latestVersion}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (asset != null)
              Text(
                '${asset.portable ? '便携版 ZIP' : '安装版 EXE'} · ${(asset.size / 1048576).toStringAsFixed(1)} MB',
              )
            else
              const Text('此版本缺少匹配的 Windows x64 更新包或有效摘要。'),
            if (result.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(result.notes),
              ),
            if (message != null) Text(message!),
            if (busy && asset != null) ...[
              LinearProgressIndicator(
                minHeight: 4,
                borderRadius: BorderRadius.circular(99),
                value: received == 0 ? null : received / asset.size,
              ),
              Text(
                received == asset.size || file != null
                    ? '正在校验更新包…'
                    : '${(received * 100 / asset.size).toStringAsFixed(1)}%',
              ),
            ],
            if (!busy && prefs != null)
              TextButton(
                onPressed: () => _defer(prefs, true),
                child: const Text('跳过此版本'),
              ),
          ],
        ),
      ),
      actions: [
        if (busy)
          CoveDesktopPill(
            onPressed: () {
              task?.cancel();
              setState(() {
                task = null;
                message = '已取消，可继续下载';
              });
            },
            child: const Text('取消'),
          )
        else ...[
          CoveDesktopPill(
            onPressed: () =>
                prefs == null ? Navigator.pop(context) : _defer(prefs, false),
            child: const Text('稍后提醒'),
          ),
          if (asset != null)
            CoveDesktopPill(
              selected: true,
              onPressed: () => _windowsAction(asset),
              child: Text(
                file == null
                    ? '下载更新'
                    : asset.portable
                    ? '打开所在文件夹'
                    : '立即安装',
              ),
            )
          else
            CoveDesktopPill(
              selected: true,
              onPressed: _releasePage,
              child: const Text('查看发布页'),
            ),
        ],
      ],
    );
  }

  Future<void> _defer(AppPreferences prefs, bool skip) async {
    try {
      await prefs.deferUpdate(
        skip ? widget.result.latestVersion.toString() : null,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => message = '提醒设置保存失败');
    }
  }

  Future<void> _releasePage() async {
    try {
      if (await launchUrl(
        widget.result.releasePage!,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on PlatformException {
      // 与系统拒绝打开链接时使用相同提示。
    }
    if (mounted) setState(() => message = '无法打开发布页');
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) return _windowsDialog();
    final result = widget.result, prefs = widget.preferences;
    final apk = result.apk;
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              (result.isPrerelease ? '发现尝鲜版 ' : '发现新版本 ') +
                  result.latestVersion.toString(),
              style: theme.textTheme.titleLarge,
            ),
            if (apk != null)
              Text('${(apk.size / 1048576).toStringAsFixed(1)} MB'),
            if (result.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(result.notes),
              ),
            if (message != null) Text(message!),
            const SizedBox(height: 12),
            if (task != null && apk != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: received / apk.size),
              const SizedBox(height: 8),
              Text(
                '${(received * 100 / apk.size).toStringAsFixed(1)}% · ${(received / 1048576).toStringAsFixed(1)} / ${(apk.size / 1048576).toStringAsFixed(1)} MB',
              ),
              CupertinoButton(
                onPressed: () {
                  task?.cancel();
                  setState(() => task = null);
                },
                child: const Text('取消'),
              ),
            ] else if (apk != null)
              CupertinoButton.filled(
                onPressed: busy ? null : install,
                child: Text(file == null ? '下载并安装' : '立即安装'),
              ),
            CupertinoButton(
              onPressed: _releasePage,
              child: Text(Platform.isAndroid ? '浏览器打开发布页' : '查看发布页'),
            ),
            if (prefs != null && !busy)
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  for (final skip in [false, true])
                    CupertinoButton(
                      onPressed: () => _defer(prefs, skip),
                      child: Text(skip ? '跳过此版本' : '稍后提醒'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
