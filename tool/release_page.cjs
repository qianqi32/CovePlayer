const { basename } = require('node:path');

const [tag, ...paths] = process.argv.slice(2);
const files = paths.map(file => basename(file));
const repo = process.env.GITHUB_REPOSITORY;
const notes = process.env.RELEASE_NOTES?.trim();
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
add('Windows', '_x64_installer.exe', 'Setup-x64', '2d7d9a', 'windows');
add('Windows', '_x64_portable.zip', 'Portable-x64', '67b7d1', 'windows');
add('Linux（体验版）', '_x64.tar.gz', 'tar.gz-x64', 'e95420', 'linux');
add('iOS（体验版，需自行签名）', '_unsigned.ipa', 'IPA-Unsigned', '555555', 'apple');

if (notes) console.log('## 更新日志\n\n' + notes + '\n');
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
