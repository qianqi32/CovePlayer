<div align="center">

<img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="96" alt="CovePlayer">

# CovePlayer

**Android 与 Windows 上的 Emby / Jellyfin 播放器**

[下载](https://github.com/qianqi32/CovePlayer/releases/latest) · [主要功能](#主要功能) · [开发文档](docs/DEVELOPMENT.md) · [问题反馈](https://github.com/qianqi32/CovePlayer/issues)

</div>

## 主要功能

- 管理多个 Emby 和 Jellyfin 媒体库，搜索影片、收藏和继续观看
- 在详情页全屏浏览、缩放艺术图，支持在 Android 和 Windows 上保存原图
- 播放本地文件、WebDAV 和 SMB 共享中的视频
- 切换音轨，加载外挂字幕和弹幕
- 通过 Trakt 或 Simkl 同步观看记录
- 在 Android 上离线下载，或通过 DLNA 投屏

## 快速开始

[下载并安装 CovePlayer](https://github.com/qianqi32/CovePlayer/releases/latest)，选择「添加服务器」登录媒体库，或选择「本地文件」直接播放。

## Android ExoPlayer 画质设置

在「设置 → 播放器 → ExoPlayer 设置」中更改选项，下次打开视频生效。两项实验功能默认关闭。

- **合成杜比视界**支持兼容的 10 位 HEVC 点播。HDR10 和单窗口 HDR10+ 可合成 P8.1，HLG 可合成 P8.4。播放信息显示合成路径和提交的 RPU 数量。屏幕是否进入杜比模式，以设备提示为准。HDR Vivid 保留原始元数据。
- **AI 插帧**使用 Android 本机的 ONNX Runtime 和 FFmpeg 软解。在自动或优先软件解码下，选择「导入或替换 RIFE 模型」，再打开插帧。支持最高 1920×1080、30 fps 的兼容 SDR 点播。播放信息可查看插帧数、推理耗时和暂停原因。设备过热、进入画中画或倍速播放时会暂停插帧。

模型需来自可信且已获授权的来源。使用不超过 64 MiB、内含权重的单文件 ONNX，输入和输出为 FP32、NCHW 排列、取值 0～1 的 RGB。支持两路三通道输入或一路六通道输入，可附加时间步长输入，也可用第七通道传入时间步长。输出为同尺寸的单路三通道中间帧。推荐动态宽高，固定尺寸不超过 921600 像素。应用不下载或同步模型。

## 许可证

[GNU GPL v3](LICENSE) · [链接例外](LICENSE-EXCEPTIONS.md) · [第三方许可](docs/THIRD_PARTY_NOTICES.md)
