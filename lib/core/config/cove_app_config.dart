import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Build-time application service configuration.
///
/// The local JSON file is consumed by the release tooling and is never added
/// to the Flutter asset bundle. Values are compiled into the application so a
/// public package does not expose the configuration as a loose file.
class CoveAppConfig {
  const CoveAppConfig({
    this.tmdbReadAccessToken = '',
    this.dandanPlayBaseUrl = 'https://api.dandanplay.net',
    this.dandanPlayAppId = '',
    this.dandanPlayAppSecret = '',
    this.traktClientId = '',
    this.traktClientSecret = '',
    this.ducklogClientId = '32827a3b87094426e4420f57498d2feb6ee5d9b948cad8be',
    this.simklClientId = '',
    this.wetrakrClientId = '',
    this.sentryDsn = '',
  });

  final String tmdbReadAccessToken;
  final String dandanPlayBaseUrl;
  final String dandanPlayAppId;
  final String dandanPlayAppSecret;
  final String traktClientId;
  final String traktClientSecret;
  final String ducklogClientId;
  final String simklClientId;
  final String wetrakrClientId;
  final String sentryDsn;

  bool get hasDandanPlayCredentials =>
      dandanPlayAppId.isNotEmpty && dandanPlayAppSecret.isNotEmpty;
  bool get hasTraktCredentials =>
      traktClientId.isNotEmpty && traktClientSecret.isNotEmpty;
  bool get hasDucklogCredentials => ducklogClientId.isNotEmpty;
  bool get hasSimklClientId => simklClientId.isNotEmpty;

  static const _compiled = CoveAppConfig(
    tmdbReadAccessToken: String.fromEnvironment('COVE_TMDB_READ_ACCESS_TOKEN'),
    dandanPlayBaseUrl: String.fromEnvironment(
      'COVE_DANDAN_PLAY_BASE_URL',
      defaultValue: 'https://api.dandanplay.net',
    ),
    dandanPlayAppId: String.fromEnvironment('COVE_DANDAN_PLAY_APP_ID'),
    dandanPlayAppSecret: String.fromEnvironment('COVE_DANDAN_PLAY_APP_SECRET'),
    traktClientId: String.fromEnvironment('COVE_TRAKT_CLIENT_ID'),
    traktClientSecret: String.fromEnvironment('COVE_TRAKT_CLIENT_SECRET'),
    ducklogClientId: String.fromEnvironment(
      'COVE_DUCKLOG_CLIENT_ID',
      defaultValue: '32827a3b87094426e4420f57498d2feb6ee5d9b948cad8be',
    ),
    simklClientId: String.fromEnvironment('COVE_SIMKL_CLIENT_ID'),
    wetrakrClientId: String.fromEnvironment('COVE_WETRAKR_CLIENT_ID'),
    sentryDsn: String.fromEnvironment('COVE_SENTRY_DSN'),
  );

  static Future<CoveAppConfig> load() async {
    const payload = String.fromEnvironment('COVE_SERVICE_BUNDLE');
    const key = String.fromEnvironment('COVE_SERVICE_KEY');
    if (payload.isEmpty && key.isEmpty) return _compiled;
    if (payload.isEmpty || key.isEmpty) {
      throw const FormatException('构建中的服务配置不完整');
    }

    final cipher = AesGcm.with256bits();
    final box = SecretBox.fromConcatenation(
      base64Decode(payload),
      nonceLength: cipher.nonceLength,
      macLength: cipher.macAlgorithm.macLength,
    );
    final bytes = await cipher.decrypt(
      box,
      secretKey: SecretKey(base64Decode(key)),
    );
    final services = jsonDecode(utf8.decode(bytes));
    if (services is! Map) throw const FormatException('构建中的服务配置无效');
    return fromJson(services);
  }

  static CoveAppConfig fromJson(Object? value) {
    if (value is! Map) return const CoveAppConfig();
    final tmdb = value['tmdb'];
    final dandan = value['dandanPlay'];
    final sentry = value['sentry'];
    final trakt = value['trakt'];
    final ducklog = value['ducklog'];
    final simkl = value['simkl'];
    final wetrakr = value['wetrakr'];
    String read(Object? source, String key) =>
        source is Map && source[key] is String
        ? (source[key] as String).trim()
        : '';
    final baseUrl = read(dandan, 'baseUrl');
    return CoveAppConfig(
      tmdbReadAccessToken: read(tmdb, 'readAccessToken'),
      dandanPlayBaseUrl: baseUrl.isEmpty
          ? 'https://api.dandanplay.net'
          : baseUrl,
      dandanPlayAppId: read(dandan, 'appId'),
      dandanPlayAppSecret: read(dandan, 'appSecret'),
      traktClientId: read(trakt, 'clientId'),
      traktClientSecret: read(trakt, 'clientSecret'),
      ducklogClientId: read(ducklog, 'clientId').isEmpty
          ? '32827a3b87094426e4420f57498d2feb6ee5d9b948cad8be'
          : read(ducklog, 'clientId'),
      simklClientId: read(simkl, 'clientId'),
      wetrakrClientId: read(wetrakr, 'clientId'),
      sentryDsn: read(sentry, 'dsn'),
    );
  }
}
