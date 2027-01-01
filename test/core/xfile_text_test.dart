import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/core/storage/xfile_text.dart';

void main() {
  test('按 UTF-8 字节读取并移除 BOM', () async {
    final file = XFile.fromData(
      utf8.encode('﻿首页、分类 Cookie（可选）'),
      name: 'sample.json',
    );
    expect(await readXFileText(file), '首页、分类 Cookie（可选）');
  });

  test('非法 UTF-8 使用 GBK 兼容解码或安全回退', () async {
    final file = XFile.fromData(
      Uint8List.fromList([0xCA, 0xD7, 0xD2, 0xB3]),
      name: 'sample.txt',
    );
    expect(await readXFileText(file), isNotEmpty);
  });
}
