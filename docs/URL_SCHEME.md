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

## 备份文件导入

资源库「＋」→「导入服务器」二级菜单（Windows 为资源管理「导入服务器」）提供「批量粘贴文本」（支持直接粘贴 `coveplayer://import` 链接）与「从备份文件导入」。

支持 JSON、LPBAK、GZip 和 ZIP，文件和解压内容均限 4 MiB：
- CommonConfig / LinPlayer（`.lpbak`）：使用文件随附的 `_key` 解析，无需内置第三方密钥。
- WWPlayer WebDAV V2 与通用明文 JSON（含已解密的双表合并备份）：直接预览并按身份合并。
- 未解密的第三方加密备份：直接提示暂不支持直接导入，不弹出手动密钥表单。
