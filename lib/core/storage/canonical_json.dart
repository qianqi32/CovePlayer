import 'dart:convert';

String canonicalJson(Object? value) => jsonEncode(_canonicalValue(value));

Object? _canonicalValue(Object? value) {
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) throw const FormatException();
    return value;
  }
  if (value is num) {
    final converted = value.toDouble();
    if (!converted.isFinite) throw const FormatException();
    return converted;
  }
  if (value is List) {
    return value.map(_canonicalValue).toList(growable: false);
  }
  if (value is Map) {
    final entries = <MapEntry<String, Object?>>[];
    for (final entry in value.entries) {
      if (entry.key is! String) throw const FormatException();
      entries.add(MapEntry(entry.key as String, _canonicalValue(entry.value)));
    }
    entries.sort((left, right) => left.key.compareTo(right.key));
    return <String, Object?>{
      for (final entry in entries) entry.key: entry.value,
    };
  }
  throw const FormatException();
}
