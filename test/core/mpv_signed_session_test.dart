import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/player/mpv_device_compat_policy.dart';
import 'package:cove_player/player/mpv_network_policy.dart';
import 'package:cove_player/player/mpv_signed_url_session.dart';
import 'package:cove_player/player/signed_url_policy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Uri.parse('https://origin.invalid/video');
  test('签发时间与到期时间', () {
    const now = 1704067200;
    int? left(String q) =>
        signedUrlRemainingSeconds(url.replace(query: q), now);
    for (final q in [
      'auth_key=1704067300-x',
      'wsabstime=${(now + 100).toRadixString(16)}',
      'wsabstime=1704067300',
      'x-amz-date=20240101T000000Z&x-amz-expires=100',
      't=$now&ttl=100',
      'expire_time=1704067300000',
    ]) {
      expect(left(q), 100, reason: q);
    }
    expect(left('ts=$now'), isNull);
    expect(MpvNetworkPolicy.reconnectOptions(url, '', enabled: false), isNull);
  });
  test('跨端口重定向去除鉴权', () async {
    final session = MpvSignedUrlSession(url, {
      'Authorization': 'demo',
      'X-Emby-Token': 'demo',
    }, (_) async {});
    final result = await session.resolve(
      client: MockClient((req) async {
        if (req.url == url) {
          return http.Response(
            '',
            307,
            headers: {'location': 'https://origin.invalid:444/file'},
          );
        }
        expect(req.headers.containsKey('Authorization'), isFalse);
        expect(req.headers.containsKey('X-Emby-Token'), isFalse);
        return http.Response(
          'x',
          206,
          headers: {'content-range': 'bytes 0-0/20'},
        );
      }),
    );
    expect(result?.url.port, 444);
    session.close();
  });
  test('字幕备份与兼容记录', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final pref = AppPreferences();
    await pref.restore();
    await pref.setExoAssRenderMode(ExoAssRenderMode.canvas);
    await pref.setExoAssMaxRenderPixels(921600);
    final saved = pref.toBackupJson();
    await pref.restoreBackupJson(saved);
    expect(pref.exoAssRenderMode, ExoAssRenderMode.canvas);
    expect(pref.exoAssMaxRenderPixels, 921600);
    expect(
      () => pref.validateBackupJson({...saved, 'exoAssMaxRenderPixels': 1}),
      throwsFormatException,
    );
    final p = MpvDeviceCompatPolicy('Google|Pixel 11 Pro|SDK37');
    expect(p.hwdec('mediacodec', 'hevc'), 'mediacodec-copy');
    expect(MpvDeviceCompatPolicy('Samsung|demo|SDK35').audioTrack, isTrue);
    await p.record('mediacodec-copy', 'h265');
    await p.record('gpu-next', '');
    await MpvDeviceCompatPolicy.load();
    expect(p.gpuNextBroken, isTrue);
    expect(p.hwdec('mediacodec', 'hevc'), 'no');
    expect(p.hwdec('mediacodec', 'av1'), 'mediacodec-copy');
    await MpvDeviceCompatPolicy.reset();
    expect(p.gpuNextBroken, isFalse);
  });
}
