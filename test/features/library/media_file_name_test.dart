import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('文件名剥离地址参数，最多双解码并保留本地百分号', () {
    expect(
      mediaFileName('https://example.invalid/%E4%B8%AD.mkv?key=abc#frag'),
      '中.mkv',
    );
    expect(mediaFileName('%25E4%25B8%25AD.mkv'), '中.mkv');
    expect(mediaFileName(r'C:\film\100%.mkv'), '100%.mkv');
    expect(mediaFileName('%FF.mkv'), '%FF.mkv');
  });
}
