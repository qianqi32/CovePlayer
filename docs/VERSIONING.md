# CovePlayer 版本号与更新渠道规范

> 本文件面向所有开发者与 AI 代理。**每次功能更新、版本构建或对外发布前，必须严格遵守以下规则。**

## 1. 强制规则：每次更新必须同步修改两处版本声明

严禁将 `pubspec.yaml` 留在旧占位值（如 `0.1.0+1`），也严禁仅通过命令行临时传入 `--build-name` / `--build-number` 而忘记更新源码声明。

每次准备新版本构建或发布时，必须**同步修改**：

1. **`pubspec.yaml`**
   ```yaml
   version: <versionName>+<buildNumber>
   ```
   例：`version: 0.1.2-dev.83+4045` 或正式版 `version: 0.2.0+4046`。

2. **`lib/app/app_version.dart`**
   ```dart
   static const releaseVersion = '<versionName>';
   static const releaseStage = '<stage>'; // 尝鲜版填 'preview'，正式版填 'stable'
   ```
   `releaseVersion` 必须与 `pubspec.yaml` 中 `+` 号前的 `<versionName>` 完全一致。

> **为什么必须两处同步？**
> 设置 / 关于页展示与更新自检依赖运行包信息及 `CoveAppVersion` 回退常量；如果漏改，用户会在关于页看到旧版本号，且检查更新会错误提示有旧版本可更新，甚至导致覆盖安装或应用内自更新器拒绝安装。

## 2. 版本号与构建号格式规范

| 渠道 | `version` 格式 | GitHub Tag | `prerelease` | `releaseStage` |
| --- | --- | --- | --- | --- |
| 尝鲜版 | `X.Y.Z-dev.N+<buildNumber>` | `vX.Y.Z-dev.N` | `true` | `preview` |
| 正式版 | `X.Y.Z+<buildNumber>` | `vX.Y.Z` | `false` | `stable` |

### 排序与递增要求

- **同基础版本排序**：正式版 `X.Y.Z` > 任意尝鲜版 `X.Y.Z-dev.N`；`X.Y.Z-dev.(N+1)` > `X.Y.Z-dev.N`。
- **`versionName` 必须严格高于线上最新**：发版或打包前先核对 GitHub 最新正式版与最新尝鲜版，确保新 `versionName` 严格更高，避免自检更新误触发升级提示。
- **`buildNumber`（Android `versionCode`）必须严格递增**：每次构建的 `+N` 必须严格大于上一个已发布或已安装版本的 `versionCode`，避免 Android 系统覆盖安装失败，或应用内自更新器触发 `version_downgrade` 拦截。

## 3. 更新渠道约定（仅保留两个渠道）

- 对外与客户端设置页**仅维护两个更新渠道**：
  1. **正式版（`stable`）**：仅接收正式版（`prerelease: false`），绝不推送 `-dev.N`。
  2. **尝鲜版（`preview`）**：接收最新尝鲜版（`prerelease: true`）与更高的正式版。
- **已永久移除「每日版（`daily`）」**：客户端设置页、文档与后续发布流程中不再新增或恢复每日版选项（历史本机保存的 `'daily'` 配置在启动时会自动平滑迁移为 `preview`）。

## 4. 构建与发布自检清单

每次更新构建或发布前逐项核对：

- [ ] `pubspec.yaml` 的 `version` 已递增（含 `+<buildNumber>`）
- [ ] `lib/app/app_version.dart` 的 `releaseVersion` 与 `releaseStage` 已同步
- [ ] 新版本号严格高于 GitHub 线上最新正式版与尝鲜版
- [ ] `buildNumber`（Android `versionCode`）严格大于上一个已发布/已安装版本
- [ ] 构建完成后，确认关于页版本号显示正确，且点击「检查更新」不会误提示旧版本
- [ ] Android 正式发布使用正式签名，且发布产物、中文更新日志与下载表符合 [DEVELOPMENT.md](DEVELOPMENT.md) 的五平台规范
