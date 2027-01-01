const { basename } = require('node:path');

const [tag, ...paths] = process.argv.slice(2);
const files = paths.map(file => basename(file));
const repo = process.env.GITHUB_REPOSITORY;
const { existsSync, readFileSync } = require('node:fs');
const { join } = require('node:path');
const notesPath = /^v\d+\.\d+\.\d+(?:-dev\.\d+)?$/.test(tag) && join(__dirname, 'release_notes', tag + '.md');
const notes = process.env.RELEASE_NOTES?.trim() ||
  (notesPath && existsSync(notesPath) ? readFileSync(notesPath, 'utf8').trim() : '');
const sections = notes.split(/^### /m);
for (const [index, title] of ['新增', '优化', '修复'].entries()) {
  const [heading, ...lines] = (sections[index + 1] || '').split(/\r?\n/).filter(line => line.trim());
  if (sections[0].trim() || heading !== title || !lines.length ||
      lines.some((line, i) => !line.trimEnd().startsWith(`${i + 1}. `))) {
    throw new Error('发布前请按 tool/release_notes/v0.1.2.md 的格式填写新增、优化、修复，各组从 1 开始编号');
  }
}
const downloads = [];

function add(platform, suffix, label, color, logo) {
  const file = files.find(name => name.endsWith(suffix));
  if (!file) return;
  const url = 'https://github.com/' + repo + '/releases/download/' + tag + '/' + encodeURIComponent(file);
  const badge = 'https://img.shields.io/badge/' + label + '-' + color + '.svg?logo=' + logo;
  const link = '<a href="' + url + '"><img alt="' + label + '" src="' + badge + '"></a>';
  const row = downloads.find(item => item.platform === platform);
  if (row) row.links.push(link);
  else downloads.push({ platform, links: [link] });
}

add('Android', '_arm64-v8a.apk', 'APK-ARM64', '168039', 'android');
add('Android', '_armeabi-v7a.apk', 'APK-ARMv7', '45bf55', 'android');

const tvRepo = process.env.TV_REPO?.trim() || 'qianqi32/CovePlayer-TV';
const tvTag = process.env.TV_TAG?.trim();
const localTvArm64 = files.find(name => name.startsWith('CovePlayer-TV-') && name.endsWith('-arm64-v8a.apk'));
const localTvArmv7 = files.find(name => name.startsWith('CovePlayer-TV-') && name.endsWith('-armeabi-v7a.apk'));
const localTvLite = files.find(name => name.startsWith('CovePlayer-TV-Lite-') && name.endsWith('.apk'));
const localTvFiles = [
  localTvArm64 && [localTvArm64, 'APK-ARM64', '168039'],
  localTvArmv7 && [localTvArmv7, 'APK-ARMv7', '45bf55'],
  localTvLite && [localTvLite, 'APK-Lite', '2ea44f'],
].filter(Boolean);
const tvLink = (baseRepo, baseTag, file, label, color) => {
  const url = 'https://github.com/' + baseRepo + '/releases/download/' + baseTag + '/' + encodeURIComponent(file);
  const badge = 'https://img.shields.io/badge/' + label + '-' + color + '.svg?logo=android';
  return '<a href="' + url + '"><img alt="' + label + '" src="' + badge + '"></a>';
};
if (localTvFiles.length > 0) {
  const verMatch = localTvFiles[0][0].match(/^CovePlayer-TV-(?:Lite-)?([0-9][^-]*?)(?:-(?:arm64-v8a|armeabi-v7a))?\.apk$/);
  const detectedTag = tvTag || (verMatch ? 'v' + verMatch[1] : '');
  const label = detectedTag
    ? 'Android TV（<a href="https://github.com/' + tvRepo + '/releases/tag/' + detectedTag + '">独立版 ' + detectedTag + '</a>）'
    : 'Android TV（独立版）';
  downloads.push({
    platform: label,
    links: localTvFiles.map(([file, text, color]) => tvLink(repo, tag, file, text, color)),
  });
} else if (tvTag) {
  const tvVer = tvTag.replace(/^v/, '');
  downloads.push({
    platform: 'Android TV（<a href="https://github.com/' + tvRepo + '/releases/tag/' + tvTag + '">独立版 ' + tvTag + '</a>）',
    links: [
      tvLink(tvRepo, tvTag, 'CovePlayer-TV-' + tvVer + '-arm64-v8a.apk', 'APK-ARM64', '168039'),
      tvLink(tvRepo, tvTag, 'CovePlayer-TV-' + tvVer + '-armeabi-v7a.apk', 'APK-ARMv7', '45bf55'),
      tvLink(tvRepo, tvTag, 'CovePlayer-TV-Lite-' + tvVer + '.apk', 'APK-Lite', '2ea44f'),
    ],
  });
} else if (tvRepo) {
  const latestUrl = 'https://github.com/' + tvRepo + '/releases/latest';
  const latestBadge = 'https://img.shields.io/github/v/release/' + tvRepo + '?label=CovePlayer-TV&amp;color=168039&amp;logo=android';
  downloads.push({
    platform: 'Android TV（独立仓库）',
    links: ['<a href="' + latestUrl + '"><img alt="CovePlayer-TV" src="' + latestBadge + '"></a>'],
  });
}

add('Windows', '_x64_installer.exe', 'Setup-x64', '2d7d9a', 'windows');
add('Windows', '_x64_portable.zip', 'Portable-x64', '67b7d1', 'windows');
add('Linux（体验版）', '_x64.tar.gz', 'tar.gz-x64', 'e95420', 'linux');
add('iOS（体验版，需自行签名）', '_unsigned.ipa', 'IPA-Unsigned', '555555', 'apple');

console.log('## 更新日志\n\n' + notes + '\n');
console.log('<div align="center"><img alt="下载量" src="https://img.shields.io/github/downloads/' +
  repo + '/' + tag + '/total?style=flat-square&amp;logo=github"></div>\n');
console.log('<table>');
console.log('  <thead align="left"><tr><th>平台</th><th>下载</th></tr></thead>');
console.log('  <tbody>');
for (const row of downloads) {
  console.log('    <tr><td>' + row.platform + '</td><td>' + row.links.join('<br>') + '</td></tr>');
}
console.log('  </tbody>');
console.log('</table>');
