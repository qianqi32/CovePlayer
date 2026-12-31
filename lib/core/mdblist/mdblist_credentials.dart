import '../storage/cove_secure_storage.dart';

class MdblistCredentials {
  static const _accessTokenKey = 'mdblist_access_token';
  static const _apiKeyKey = 'mdblist_api_key';

  Future<({String? accessToken, String? apiKey})> read() async => (
    accessToken: await coveSecureStorage.read(key: _accessTokenKey),
    apiKey: await coveSecureStorage.read(key: _apiKeyKey),
  );

  Future<void> save({String? accessToken, String? apiKey}) async {
    if (accessToken?.trim().isNotEmpty == true) {
      await coveSecureStorage.write(key: _accessTokenKey, value: accessToken!.trim());
    }
    if (apiKey?.trim().isNotEmpty == true) {
      await coveSecureStorage.write(key: _apiKeyKey, value: apiKey!.trim());
    }
  }

  Future<void> clear() async {
    await Future.wait([
      coveSecureStorage.delete(key: _accessTokenKey),
      coveSecureStorage.delete(key: _apiKeyKey),
    ]);
  }
}
