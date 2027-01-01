import 'dart:convert';

import 'package:charset/charset.dart';
import 'package:file_selector/file_selector.dart';

/// 统一按字节读取用户导入的文本，避免 Android XFile 内存实现丢失 UTF-8 编码。
Future<String> readXFileText(XFile file) async {
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return '';
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('﻿') ? text.substring(1) : text;
  } on FormatException {
    final encoding = Charset.detect(bytes, orders: [gbk, utf8]);
    final text =
        encoding?.decode(bytes) ?? utf8.decode(bytes, allowMalformed: true);
    return text.startsWith('﻿') ? text.substring(1) : text;
  }
}
