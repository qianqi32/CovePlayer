import 'dart:async';
import 'features/library/media_rating_snapshot_store.dart';

import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/cove_fluent.dart' show loadCoveFontWeights;
import 'app/device_capabilities.dart';
import 'core/config/cove_app_config.dart';
import 'core/diagnostics/crash_report.dart';
import 'core/diagnostics/crash_reporter.dart';
import 'core/diagnostics/runtime_diagnostic_log.dart';
import 'core/storage/cove_storage_backend.dart';
import 'core/storage/app_preferences.dart';
import 'features/player/windows_external_mpv_session.dart';

import 'player/mpv_dv_render_policy.dart';
import 'core/network/trusted_certificate_store.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      installCoveStorageBackend();
      final (appConfig, _, _, _) = await (
        CoveAppConfig.load(),
        DeviceCapabilities.initialize(),
        loadCoveFontWeights(),
        WindowsExternalMpvSessionManager.shared.initialize(),
      ).wait;
      CrashReporter.instance.configureSentryDsn(appConfig.sentryDsn);
      try {
        await CrashReporter.instance.initialize();
      } on Object {
        CrashReporter.instance.installGlobalHandlersNow();
      }
      if (DeviceCapabilities.environment.isNotEmpty) {
        try {
          await MpvDvCache.local.load(DeviceCapabilities.environment);
        } on Object catch (error) {
          RuntimeDiagnosticLog.instance.record(
            level: RuntimeDiagnosticLevel.warning,
            category: RuntimeDiagnosticCategory.playback,
            event: 'mpv_probe_load_failed',
            fields: {'type': error.runtimeType},
          );
        }
      }
      await TrustedCertificateStore.local.initialize();
      final ratingCache = MediaRatingSnapshotStore.shared.load();
      final preferences = AppPreferences(config: appConfig);
      try {
        await preferences.restore();
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.app,
          event: 'preferences_restore_failed_before_run_app',
          fields: {'error_type': error.runtimeType.toString()},
        );
      }
      CrashReporter.instance.recordBreadcrumb(CrashBreadcrumbKind.appReady);
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.app,
        event: 'app_ready',
      );
      await ratingCache;
      runApp(CovePlayerApp(config: appConfig, preferences: preferences));
    },
    (error, stackTrace) {
      if (CrashReporter.shouldIgnoreUnhandled(error, stackTrace)) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.app,
        event: 'unhandled_error',
        fields: {'source': 'zone', 'error': error},
      );
      unawaited(
        CrashReporter.instance.captureUnhandled(
          error,
          stackTrace,
          source: CrashReportSource.zone,
          fatal: false,
        ),
      );
    },
  );
}
