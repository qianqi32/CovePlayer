# Android 与 Windows 功能对照

新增跨平台能力须双端同步交付。核对入口、设置保存、运行时读取和失败提示，再更新本表与 `test/contracts/platform_parity_contract_test.dart`。单平台专属功能须登记豁免，注明原因。版本与渠道遵循 [版本规范](VERSIONING.md)。

| 能力 | Android · Cupertino / Prism | Windows · Cinema |
| --- | --- | --- |
| 本地与 NAS | 文件夹加入媒体库、海报墙、搜索 | 文件服务 → 刮削海报墙，聚合搜索可查媒体库。支持本地、SMB、WebDAV 加库，库菜单提供增量扫描和匹配管理，详情可播片 |
| Forward | 组件中心，Android WebView | 文件服务 → Forward 组件中心，隐藏 WebView2。两端共享 assets/scripts/forward.js、待安装确认、重试、忽略和详情线路、剧集播放 |
| 追剧 | 服务 → 同步 | 备份与同步 → 同步服务。两端均提供 Trakt、DuckLog、Simkl、WeTrakr、Bangumi、AniList。Windows 的 Simkl 与 WeTrakr 支持浏览器和设备码 |
| 外观 | 自定义字体与背景 | 外观与布局 → 字体与页面背景，字体同步应用至 Material 与 Fluent。服务器首页支持默认色、推荐影片背景图、轮播动态取色 |
| 播放 | 引擎与内核参数、版本偏好、选集、按钮 | 播放器 → 自动 / MPV / MDK，随内核显示参数。无偏好和八种质量偏好、记住画质、兜底内核、选集位置、自定义按钮，MPV 增益 0 至 +12 dB、弱网重连和杜比视界三档 |
| 输入 | 触控手势 | 交互与快捷键，支持鼠标双击、滚轮和键盘快捷键 |
| 字幕、元数据 | AI 翻译、TMDB | 备份与同步 → AI 翻译、TMDB。复用多服务独立密钥存储、API 与图片地址及默认值重置 |
| 数据、弹幕 | 缓存、弹幕 | 媒体库 → 分类清理，弹幕与字幕 → 多行屏蔽关键词、来源顺序 |
| 搜索 | 设置搜索 | 设置搜索和 Ctrl+K 共用设置索引，Ctrl+K 同时提供文件服务入口 |
| 安全更新 | ABI 匹配、APK 签名校验与系统安装 | 根据便携标记匹配 x64 ZIP 或 EXE，要求发布摘要，校验后定位压缩包或启动安装。共用 HTTPS 白名单、续传、稍后提醒和跳过版本 |

## 单平台豁免

- Android 的 Media3、系统安装权限和文档树依赖 Android 原生 API。
- Windows 的三态导航、桌面窗口控制、应用音频会话静音、物理键盘命令面板、WebView2、便携 ZIP 和安装程序依赖桌面运行环境。

契约测试检查源码连接和版本一致性。发布验收还需按 [开发指南](DEVELOPMENT.md) 实测媒体、账号授权和更新流程。
