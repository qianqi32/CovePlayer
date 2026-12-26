import 'dart:convert';

import 'cove_secure_storage.dart';

Future<Map<String, dynamic>?> read(String key) async {
  final raw = await coveSecureStorage.read(key: key);
  if (raw == null) return {};
  final value = jsonDecode(raw);
  if (value is List && key.endsWith('_pending_history')) {
    return {for (var i = 0; i < value.length; i++) i.toString(): value[i]};
  }
  return value as Map<String, dynamic>;
}

Future<void> write(String key, Map<String, dynamic> rows, {String? changed}) =>
    coveSecureStorage.write(key: key, value: jsonEncode(rows));
