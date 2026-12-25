import 'dart:convert';

import 'cove_secure_storage.dart';

Future<Map<String, dynamic>?> read(String key, int shards) async {
  final raw = await coveSecureStorage.read(key: key);
  return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
}

Future<void> write(
  String key,
  Map<String, dynamic> rows,
  int shards, {
  String? changed,
}) => coveSecureStorage.write(key: key, value: jsonEncode(rows));
