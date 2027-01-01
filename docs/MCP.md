# MCP 远程控制

在手机和平板的「设置 → 服务」或 Windows 的「设置 → 同步」打开「MCP 远程控制（Agent）」。服务默认关闭，开启后默认只读。本机地址为 `http://127.0.0.1:18932/mcp`。跨设备时另行允许局域网连接，使用设置页显示的局域网 IPv4。Android 可通过前台通知停止服务。

电视 Modern 和 Lite 在「遥控器」中开启，默认端口 18933，启用后直接监听局域网。选择「扫码获取客户端配置」，在可信设备上扫描屏幕中的 JSON。二维码显示 60 秒，密钥在重置前持续有效。Android 5.0 以下的系统 NSD 只能发布基本服务，无法设置 TXT 字段。

## 连接

支持 Streamable HTTP 的客户端可直接粘贴设置页复制的配置。若客户端单独填写字段，选择 HTTP，填写设备的 /mcp 地址，并在 Authorization 请求头使用 Bearer 加空格及该设备的密钥。多台设备应使用不同的客户端配置名称。协议优先使用 2025-03-26，也接受 2024-11-05。局域网发现使用 `_coveplayer-mcp._tcp.`，发现失败可手动填写地址。GET /health 仅提供应用、版本、平台和运行状态。

只支持 stdio 时，在客户端的安全环境变量配置中设置 `COVE_MCP_URL` 和 `COVE_MCP_TOKEN`，后者只填密钥。使用 Node.js 18 或更新版本，并把脚本路径改为绝对路径。

```json
{
  "mcpServers": {
    "CovePlayer": {
      "command": "node",
      "args": ["D:/Work/emby/player/CovePlayer/tool/cove_mcp_bridge.mjs"]
    }
  }
}
```

## 权限与隐私

- HTTP 明文传输。只在可信局域网启用，勿做公网端口映射。配置、剪贴板和二维码包含密钥，泄露后应立即重置并重新配对。密钥不随 WebDAV 备份同步。
- 只读权限可查询可见服务器、搜索、续播、详情、放送日历和播放状态。控播、切轨、弹幕、已看和收藏操作需单独授权。先用 list_servers 获取本次运行的 serverId，再通过搜索获取 itemId。切轨使用当前 get_playback_state 的索引。
- 可读取 `cove://player/now-playing`、`cove://player/diagnostics` 和 `cove://library/continue-watching`。各内核可提供的诊断字段不同。播放请求返回 accepted 表示已受理，可再查询状态确认播放。
- 调用记录仅在内存保留最近 30 条，电视保留 20 条，不记录请求参数。服务随应用进程运行。
