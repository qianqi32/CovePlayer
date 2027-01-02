# CovePlayer 外部调用

Android 安装后可从浏览器打开。Windows 在「关于 → Windows 文件关联」注册一次协议，已运行时由现有窗口接收。推荐使用小写入口，并用 URLSearchParams 等标准编码器对每个参数值编码一次。避免把凭据放入链接，浏览器历史、系统启动参数或其他协议处理程序可能记录它们。请优先只传地址和用户名，由用户在预览页补填密码。

## 播放

`coveplayer://play?url=https%3A%2F%2Fmedia.example.org%2Fmovie.mp4&position=90`

也支持 `coveplayer://x-callback-url/play`。总长不超过 16384 字符，每个参数只能出现一次。

| 参数 | 说明 |
| --- | --- |
| url | 必填，HTTP(S) 视频地址，不含用户信息 |
| title | 标题，最多 160 字 |
| position | 默认 0，支持 90、90s 或 90000ms，最大 7 天 |
| sub | HTTP(S) 外挂字幕地址 |
| headers | JSON 对象，仅允许 User-Agent、Referer、Origin、Accept、Accept-Language、Cache-Control，每个值最多 1024 字符 |

## 导入服务器

`coveplayer://import`、`coveplayer://import-server`、`coveplayer://x-callback-url/import` 共用以下参数。链接最多 32 KiB，Windows 还受系统命令行长度限制。

| 参数及别名 | 说明 |
| --- | --- |
| type / serverType / protocol | emby（默认）、jellyfin、plex、fnos |
| url / href / address / serverUrl | 主线路 HTTP(S) 地址，禁止用户信息、查询参数和片段 |
| host、scheme、port、path | 没有 url 时提供主机，协议默认为 https，端口 1–65535，可选路径 |
| name / title / displayName / serverName | 显示名，最多 120 字 |
| remark / note | 备注，最多 240 字 |
| username / user | 用户名，使用令牌时可省略 |
| password / pass / pwd | 可选，填写后优先使用密码验证。Plex 请使用令牌 |
| token / accessToken、userId | 可选，密码为空时使用令牌校验，Emby 和 Jellyfin 未指定用户 ID 时查询当前用户 |
| icon / iconUrl | HTTP(S) 图标地址，不含用户信息 |
| danmuUrl / danmu | 弹幕接口，可在确认前清空 |
| routes / backupHref / lines | 备用线路 JSON 字符串数组或含 name、url 的对象数组，也可用逗号或换行分隔，单项写作“地址;名称”或“名称;地址” |
| route / backup | 可重复，每个参数一条线路 |
| address1、address1name 或 line1、line1title | 从 1 连续编号，名称可省略 |

```js
const params = new URLSearchParams({
  url: 'https://media.example.org',
  username: 'demo',
  name: '家庭影院',
  routes: JSON.stringify([
    {name: '移动优化', url: 'https://mobile.example.org'},
    {name: '备用', url: 'https://backup.example.org'}
  ])
})
location.href = 'coveplayer://import?' + params.toString()
```

备用线路去重后最多 64 条。导入链接及备份均先在本机解析，用户可检查账号、修改地址和取消勾选。仅确认后才联网验证，按身份合并，不删除其他服务器。设备标识由 CovePlayer 生成。请勿向不可信的主线路提交密码或令牌。

## 本机备份解密规则

播放器图标用于标识备份来源，商标归各自权利人所有。[LinPlayer 图标](https://github.com/zzzwannasleep/LinPlayer/blob/main/apps/windows-slint/assets/logo.png) 取自其开源项目，随附 [AGPL v3 许可](../assets/licenses/LinPlayer-AGPL.txt)。

手机在资源库「＋」中选择「从其他播放器导入」，Windows 在资源管理中选择「导入服务器」，可拖入单个备份文件。点击播放器查看格式说明，或直接选择文件自动识别。WWPlayer 读取 WebDAV V2 JSON 中的服务器和当前线路。小幻影视读取 RPB 内的 config.json 或已解密的连接器 JSON，仅导入 Type 3 的 Emby 账号，不迁移历史或应用设置。加密 RPB 需自行提供 AES-128-CBC 规则。可在「管理解密规则」中添加、替换或删除本机规则。

支持 JSON、LPBAK、RPB、GZip 和 ZIP，文件和解压内容均限 4 MiB。仅使用有权读取的备份。CommonConfig 使用随文件提供的参数。其他加密备份需自行提供规则。规则文件为 JSON 对象，字段如下。

| 字段 | 取值 |
| --- | --- |
| algorithm | aes-128-cbc、aes-256-cbc、aes-128-gcm、aes-256-gcm、aes-128-ecb、aes-256-ecb。旧规则 cbc、gcm、ecb 按密钥长度选择位数 |
| key、iv | 密钥和可选 IV 字符串，默认 UTF-8。ECB 忽略 IV |
| keyMode | raw、hex、sha256 或 pbkdf2-hmac-sha256。PBKDF2 未指定位数时默认 256 位 |
| salt、iterations | 选择 PBKDF2 时必填，分别为非空盐值和 1 至 600000 的整数 |
| keyHex、ivHex、saltHex | 布尔值，开启后先按十六进制解码。兼容旧版 hashKey |
| ivMode | raw、hex、key-head16（派生密钥前 16 字节）、sha256-head16、sha256-tail16（IV 摘要前或后 16 字节）。兼容 direct、first、last |

密文字段采用 Base64。CBC 和 ECB 严格校验 PKCS#7。GCM 使用尾随 16 字节认证标签，无附加认证数据，支持 `Base64(nonce):Base64(密文及标签)`。未填 IV 时从单段密文开头读取 16 字节（CBC）或 12、16 字节（GCM）。Yamby configs 和旧版 servers 使用独立规则。规则仅在勾选后保存在本机，可从批量导入窗口清除，不进入 WebDAV 或偏好备份。
