import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_modal.dart';
import '../storage/app_preferences.dart';
import 'apk_update_downloader.dart';
import 'release_update_checker.dart';

Future<void> showUpdateSheet(
  BuildContext context,
  ReleaseUpdateCheck result,
  AppPreferences? preferences,
) => showCoveAdaptiveSheet<void>(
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
  ApkUpdateDownloader? task;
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

  @override
  Widget build(BuildContext context) {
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
              onPressed: () async {
                if (!await launchUrl(
                      result.releasePage!,
                      mode: LaunchMode.externalApplication,
                    ) &&
                    mounted) {
                  setState(() => message = '无法打开发布页');
                }
              },
              child: Text(Platform.isAndroid ? '浏览器打开发布页' : '查看发布页'),
            ),
            if (prefs != null && !busy)
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  for (final skip in [false, true])
                    CupertinoButton(
                      onPressed: () async {
                        try {
                          await prefs.deferUpdate(
                            skip ? result.latestVersion.toString() : null,
                          );
                          if (context.mounted) Navigator.pop(context);
                        } catch (_) {
                          if (mounted) setState(() => message = '提醒设置保存失败');
                        }
                      },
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
