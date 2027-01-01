# CovePlayer 开发指南

本文集中记录本地开发、构建、验证和发布。模块边界见 [ARCHITECTURE.md](ARCHITECTURE.md)，版本号与构建号递增铁律见 [VERSIONING.md](VERSIONING.md)。

## 环境与启动

- Flutter 3.47.2 / Dart 3.13.2
- JDK 17
- Android SDK（最低 API 26）
- Windows 构建需要 Visual Studio C++ 桌面工具链

```powershell
flutter pub get
flutter doctor
flutter devices
flutter run -d <设备 ID>
```

Android 使用 AGP 9.0.1 Built-in Kotlin。`sentry_flutter` 当前仍会触发独立 Kotlin Gradle Plugin 告警，升级依赖前需确认上游兼容性。

## 本地服务配置

复制配置模板：

```powershell
Copy-Item config/cove_config.json.example config/cove_config.json
```

本地文件可配置 TMDB、弹弹 Play、Simkl、Sentry 和 Trakt。在 `config/cove_config.json` 的 `trakt.clientId`、`trakt.clientSecret` 填写 Trakt 应用授权信息，再用下述脚本构建；留空时相关功能会明确提示未配置。文件已被 Git 忽略，构建脚本通过 `tool/seal_services.dart` 生成临时构建配置；不要提交、打印或写入发布说明。编译进客户端的凭据仍可被提取。本地打包脚本默认不注入弹弹 Play 和 Trakt 的客户端密钥；只有凭据所有者明确接受可提取风险时才使用下述开关。若需要保护密钥，应另行部署授权代理。

Trakt 账户授权用于已看同步；Android TV 的“Trakt 我的”使用设备码授权，手机、平板和桌面端使用浏览器授权回调。Trakt 应用需要登记精确的 `coveplayer://oauth/trakt` 回调地址，Windows 桌面端还需要系统 WebView2。账户设置中的已看同步默认关闭；开启后，服务端剧集看完且系列具有 TMDB ID 和季集号时，优先用剧集 TMDB ID 向 Trakt 发送完成 scrobble，否则用系列 TMDB ID 与季集号单向写入已看历史。失败记录留在本机，可在账户页查看并手动重试；本地视频和无法可靠匹配的剧集不会按标题猜测上报。Trakt 令牌和待同步队列不进入 WebDAV 偏好备份。

需要完整私有配置的 Android Debug 包使用：

```powershell
.\tool\build_android_debug.ps1
```

## 构建

```powershell
flutter build apk --release
flutter build windows --release
```

Windows 必须分发完整的 `build/windows/x64/runner/Release/`。

本地 Beta 统一使用：

```powershell
.\tool\package_beta_release.ps1
```

脚本默认生成 Android ARM64、Android TV ARMv7、Windows x64 便携包与安装程序。`-SkipWindowsInstaller` 可跳过 Windows 安装程序；`-UpdateLogPath <文件>` 可附带更新日志。`-AllowClientDandanSecret` 与 `-AllowClientTraktSecret` 分别显式注入本地弹弹 Play 和 Trakt 凭据，包括可提取的密钥；未启用时对应功能显示未配置。本地打包版本为 `<version>-<9 位 Git 哈希>+<Git 提交数>`，产物如 `CovePlayer_android_<发布版本>_arm64-v8a.apk`，输出位于 `dist/CovePlayer_<发布版本>/`。`pubspec.yaml` 中的 `+1` 是非发布构建的占位值，本地脚本的 Android `versionCode` 使用完整 Git 历史的提交数；旧日期编号的 APK 无法被较小 `versionCode` 的新包直接覆盖升级。线上构建号由下方 Release 工作流分配。

Windows 便携包通过根目录的 `CovePlayer.portable` 标记启用 `userdata/`；安装版使用系统用户数据目录。

## Android 视频输出

Exo 默认走 MediaCodec。P7 转换先从 HEVC 基础层 SPS 读取位深和色彩参数，缺失字段沿用容器声明。只有 10 位 BT.2020 PQ 且未声明全范围时，播放诊断才标记 HDR10 基础层。预载接管时复核当前显示模式。用户主动开启合成杜比后，播放器按 HDR10 静态信息或单窗口 ST 2094-40 的 MaxRGB 生成 P8.1，按 HLG 映射生成 P8.4。合成 RPU 不含原厂逐场景调色。CUVA 005.1 数据保留在原始 HEVC 码流中，诊断中的 MaxRGB 是最小、平均、最大三个 12 位编码值。

Exo 软件解码动态链接现有 Android MPV 包中的 FFmpeg 8.0.1。更新 `mpvRevision` 时同步核对 libavcodec、libavutil、libswscale 的 ABI 和公共头文件。插帧用 ONNX Runtime CPU 执行，动态模型按长边 512、320、192 像素分档，尺寸对齐到 32。每 20 次按 p95 与原帧间隔的 75% 比较，严重超时提前降档。固定尺寸模型不改输入大小，超出预算时停止插帧。计数只包含成功提交到 Surface 的中间帧。

现有 Android MPV 使用带 `dv_p7_mode` 的构建。诊断读取实际解码器、像素格式与 gpu-next 重映射阶段。P010 只说明像素布局，无法单独证明 RPU 已参与纠色。当前构建没有逐帧 RPU 应用计数接口，保留未确认状态，不叠加其他播放器的二进制补丁。

## Windows libmpv

项目通过 `third_party/media_kit` 保留 Windows 回调销毁修复，并通过 `third_party/media_kit_libs_windows_video` 固定本地 libmpv 包。不要用独立 `mpv.exe` 替换 `libmpv-2.dll`。

Windows 发布构建固定使用 zhongfly 的 x86_64 通用版（2026-12-17，af46702b05）。Actions 按插件 CMake 配置缓存归档；缓存可能被回收，不是永久镜像。更换内核后仍需完成下列播放验收。

`.github/workflows/build-libmpv-candidate.yml` 可手动生成核心、字幕缓存或 graphics/spatial 候选包，但不会自动替换发行 DLL。候选晋级必须同时满足：

1. 构建清单、ABI 与能力标记检查通过；
2. Emby、Jellyfin、Emya 的 Direct Play/Stream、转码和 Range 场景有真实结果；
3. D3D11VA、字幕切换、HDR/音频适用场景、窗口重挂载和退出无回归；
4. 固定基线与回滚路径仍然保留；
5. 结果来自 CovePlayer 实际播放，不能用独立 `mpv.exe` 或字符串检查替代。

候选构建产生的 `BUILD_MANIFEST.txt` 应随验收记录保存。

## MDK 构建与能力边界

Android 与 Windows 可在共享播放器设置中选择 MDK，普通服务器播放可在播放中切换内核；离线缓存保持 Media3，来源拥有生命周期的本地播放不提供会话内切换内核。

`third_party/fvp` 是本地维护的 fvp 0.33.1，原生 SDK 固定为 v0.32.0。首次构建从上游获取对应平台 SDK，后续复用插件真实目录下的本地缓存；SDK 归档和解压目录不纳入源码提交。Windows 发布仍须分发完整目录，包括 `fvp_plugin.dll`、`mdk.dll` 及其编解码依赖。

MDK 复用现有控制层、请求头、续播、字幕、音轨和会话上报，支持截图及原生逐帧跳转。当前纹理输出使用 SDK 默认的 SDR 色彩空间，HDR 内容由 SDK 映射到 SDR，不宣称 HDR 显示直通；双字幕和字幕延迟未开放。原生组件许可文本随 Flutter assets 打包，公开分发前仍需核对原生二进制的对应源码与许可义务。

## Android 签名

本地正式签名需要同时提供：

```text
COVE_KEYSTORE_PATH
COVE_KEYSTORE_PASSWORD
COVE_KEY_ALIAS
COVE_KEY_PASSWORD
```

缺少任一项时，打包脚本生成带 `-test-release` 后缀的测试证书 APK。测试证书与正式证书不能互相覆盖安装。

GitHub Actions 使用 `COVE_KEYSTORE_BASE64` 和其余三个同名 Secrets。签名材料不得进入仓库、日志或发行说明。

## 验证与发布门禁

CI 执行架构检查、格式检查、静态分析和测试。只修改文档时，检查 Markdown 链接和 `git diff --check` 即可；修改平台桥、原生 Runner 或发布脚本时，额外构建受影响平台。

发布前至少记录应用版本、Git 版本点、平台/设备、服务版本、媒体格式、操作步骤、实际结果和脱敏日志。构建成功不能替代真实设备、真实服务与真实媒体验收。

稳定发布应覆盖声明支持的平台和关键路径：

- Android：覆盖升级、前后台、方向/PiP、Media3/MPV、字幕弹幕与离线下载；
- Android TV/Cast：遥控器焦点、解码能力、发现、断连与转码回退；
- Windows：DPI/多显示器、窗口恢复、媒体键、字幕、libmpv 生命周期；
- 服务与来源：Emby/Jellyfin、根路径与 `/emby`、SMB/WebDAV Range 和取消。

未完成实际验收的平台不得在发布说明中宣称已支持。

## CI 与 GitHub Release

| 工作流 | 触发 | 作用 |
| --- | --- | --- |
| `.github/workflows/ci.yml` | `main` 推送、Pull Request | 常规质量检查 |
| `.github/workflows/release.yml` | 手动、标签、可选主分支推送和每周计划 | 构建验收包、尝鲜版或正式版 |
| `.github/workflows/channels.yml` | 发布流程结束、每天、手动 | 将每日版和尝鲜版写入独立的 channels 分支 |
| `.github/workflows/build-libmpv-candidate.yml` | 手动 | 生成 libmpv 候选包 |
| `.github/workflows/ios.yml` | 手动（main） | 在 macOS（可选 `macos-15-intel` / `macos-15` / `macos-26`，默认 `macos-15-intel`）上生成未签名的 iOS 真机 IPA，不发布 |
| `.github/workflows/linux.yml` | 手动（main） | 在 Ubuntu 24.04 上生成 Linux x64 压缩包 |

### 标准发布与补挂约定

1. **仓库分工**：日常开发使用 `CovePlayer`，对外发布使用 `CovePlayer-Public`（`qianqi32/CovePlayer`），Android TV 源码独立维护在 `CovePlayer-TV`（`qianqi32/CovePlayer-TV`）。
2. **中文更新日志**：从 v0.1.2 起，正式版和尝鲜版均沿用 [v0.1.2 编号格式](../tool/release_notes/v0.1.2.md)。在「更新日志」下依次列出「新增」「优化」「修复」，每组从 1 开始编号，每条说明一项用户可感知的变化。注明平台与使用限制，验收说明另列。正式版以上一个正式版为基线，合并期间所有尝鲜版及后续改动，去重并剔除已撤回功能。尝鲜版只列上次公开发布后的变化。
3. **五平台统一资产与下载徽章表**：每个对外版本尽量配齐 5 个平台，统一由 `tool/release_page.cjs` 生成总下载量徽章与 shields.io 下载表（顺序：Android、Android TV、Windows、Linux、iOS）：
   - **Android & Windows**：由 `release.yml` 自动构建并随 Release 上传。
   - **Linux x64**：运行 `linux.yml`（填入相同 `release_version`），使用 `ubuntu-24.04` 并保留 `libwebkit2gtk-4.1-dev`、`libsoup-3.0-dev`、`libcurl4-openssl-dev`、`libssl-dev`、`zlib1g-dev`、`libmpv-dev` 等依赖；产物 `CovePlayer_linux_*_x64.tar.gz` 上传至同一 Release。
   - **iOS 未签名 IPA**：运行 `ios.yml`（填入相同 `release_version`、`simulator=false`）；GitHub macOS ARM64 池排队拥堵时默认使用 `macos-15-intel`，工作流会自动处理 Xcode `< 26` SDK 下 `connectivity_plus` 的 `isUltraConstrained` 兼容；产物 `CovePlayer_ios_*_unsigned.ipa` 上传至同一 Release。
   - **Android TV 独立版资产镜像**：从 `qianqi32/CovePlayer-TV` 最新正式版下载 3 个核心包（`CovePlayer-TV-<ver>-arm64-v8a.apk`、`CovePlayer-TV-<ver>-armeabi-v7a.apk`、`CovePlayer-TV-Lite-<ver>.apk`）并直接上传到本次 `CovePlayer` Release 资产列表，用户无需跳转外部仓库即可下载（文件名使用连字符，不与手机端 `_arm64-v8a.apk` 冲突；`x86` / `x86_64` 仍引导至 TV 独立发布页）。`tool/release_page.cjs` 会优先自动识别本版本中的 TV 资产并生成本版本直链，未附带时回退到 `CovePlayer-TV/releases/latest` 动态徽章。
4. **补传后刷新与核验**：所有补挂资产上传完成后，须按线上最新完整资产列表重新运行 `tool/release_page.cjs`（以 UTF-8 编码提交）刷新 Release 正文，并复核全部资产大小、中文显示与下载链接有效性。

公开发布前准备 `tool/release_notes/<完整标签>.md`，也可手动填写 `release_notes` 覆盖文件内容。正文从三级标题开始，脚本自动添加「更新日志」。发布页按本次上传的文件生成下载表。Linux 与 iOS 体验包在 main 单独构建，补发时填写对应的 `release_version`（如 `0.1.1-dev.16`），上传后按实际附件更新下载表。

在 Actions 运行 **iOS unsigned IPA**，下载并解压 `ios-unsigned`。工作流从固定 Flutter 模板生成 iOS 工程，复用 Release 的服务配置。IPA 需自行签名才能安装，不是 TestFlight 包。首次验收请使用测试账号，确认局域网授权、登录、播放、字幕和重启后的凭据保存。

Release 工作流从 Actions Secrets 读取 `COVE_TMDB_READ_ACCESS_TOKEN`、`COVE_TRAKT_CLIENT_ID`、`COVE_TRAKT_CLIENT_SECRET`、`COVE_SIMKL_CLIENT_ID`、`COVE_DANDAN_PLAY_APP_ID` 和 `COVE_DANDAN_PLAY_APP_SECRET`。Trakt 和弹弹 Play 各自的两项必须成对填写。未配置的服务不内置凭据。Simkl 回调地址为 `coveplayer://oauth/simkl`。Android 和 Windows 构建使用 AES-GCM 打包配置，解密材料也会随客户端分发，只能避免直接明文存放。仅配置服务商允许分发的应用信息。

手动运行 Release 选择 publish=preview_build，按 pubspec.yaml 的尝鲜版本号生成正式签名 Android 包和 Windows 包，仅上传 Actions 产物。此模式要求 TMDB、Trakt、弹弹 Play、Simkl 和 Sentry 配置完整。

手动运行 Release 默认只生成测试签名包。在 main 上保持 publish=none 并勾选 signed_android 可只生成正式签名 Android 验收包，从 android-apks 下载。验收包不发版。签名验收和公开发布要求四项签名 Secrets 齐全，否则停止。

在 main 手动选择 publish=preview 会发布 GitHub 预发布版，如 0.1.1-dev.9；publish=stable 会立即发布正式版（也用于紧急修复）。目标版本取 GitHub 最新正式版的补丁号加一。也可推送更高的 vX.Y.Z 正式标签指定版本。公开发布自动生成 GitHub 更新说明，只有正式版标记 Latest。

手动发布尝鲜版与仅构建尝鲜包共用 pubspec.yaml 声明的版本号与 Android versionCode，要求五项服务配置齐全。自动构建从 Release 第 67 次运行的构建号 4040 起按运行编号递增。编号可跳号，不依赖提交数；同一提交转正式版也有新构建号。请勿重置工作流编号或用旧运行重新发布，失败后应发起新运行。

可选仓库变量（Settings → Secrets and variables → Actions → Variables），默认关闭：

- COVE_AUTO_PREVIEW=true：main 推送自动发布尝鲜版。
- COVE_AUTO_STABLE=true：每周一北京时间 08:00 检查最新完整尝鲜包，满 72 小时且对应 main 提交的 Verify 成功后，从该提交重新构建正式版。未满足条件则本周跳过，不回退到旧提交。

首个正式版从 `0.1.0` 开始，不迁移测试版数据。Android 同包名换签名需要卸载测试版再安装，卸载会删除应用本地数据。后续发布沿用正式签名，并确保构建号递增。

关于 → 更新渠道默认正式版，仅保存在本机。客户端更新渠道仅保留**正式版（`stable`）**与**尝鲜版（`preview`）**，不再使用「每日版」。所有渠道都会接收更高的正式版；尝鲜版同时跟随最新尝鲜版预发布。每次更新构建与发布前，必须按 [VERSIONING.md](VERSIONING.md) 同步修改 `pubspec.yaml` 与 `lib/app/app_version.dart`，确保版本号与构建号严格递增。
