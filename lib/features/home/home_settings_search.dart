part of 'home_page.dart';

enum _MobileSettingsPage {
  theme('常规 · 主题'),
  display('常规 · 展示'),
  general('常规 · 通用'),
  components('常规 · 组件'),
  playback('播放 · 播放'),
  gestures('播放 · 手势'),
  subtitles('播放 · 字幕'),
  audio('播放 · 音频'),
  danmaku('播放 · 弹幕'),
  sync('服务 · 同步'),
  moviePilot('服务 · MoviePilot'),
  tmdb('服务 · TMDB'),
  translation('服务 · AI 翻译'),
  downloads('数据 · 下载'),
  cache('数据 · 缓存'),
  backup('数据 · 备份'),
  about('数据 · 关于');

  const _MobileSettingsPage(this.path);
  final String path;
}

String _cupertinoSearchPath(
  CoveLocalizations l10n,
  _SettingsSearchEntry setting,
) => l10n.text(setting.mobilePage.path);

class _SettingsSearchDialog extends StatefulWidget {
  const _SettingsSearchDialog();

  @override
  State<_SettingsSearchDialog> createState() => _SettingsSearchDialogState();
}

class _SettingsSearchDialogState extends State<_SettingsSearchDialog> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final needle = _query.text.trim().toLowerCase();
    final grouped =
        !isWindowsDesktop &&
        (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino ||
            MediaQuery.sizeOf(context).width <
                _SettingsTabState._wideSettingsBreakpoint);
    final settings = _matchingSettings(context, needle);
    return CoveDialog(
      title: Text(l10n.text('搜索设置')),
      content: SizedBox(
        width: 420,
        height: (MediaQuery.sizeOf(context).height * .62)
            .clamp(260.0, 560.0)
            .toDouble(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CoveTextField(
              controller: _query,
              autofocus: true,
              prefix: const Icon(Icons.search_rounded),
              placeholder: l10n.text('主题、字幕、缓存…'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: settings.isEmpty
                  ? Center(
                      child: Text(
                        l10n.text('没有匹配的设置项'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    )
                  : ListView.builder(
                      itemCount: settings.length,
                      itemBuilder: (context, index) {
                        final setting = settings[index];
                        return CoveSettingsTile(
                          key: ValueKey('settings-search-${setting.id}'),
                          icon: _settingsDestinationIcon(setting.destination),
                          title: l10n.text(setting.title),
                          subtitle: grouped
                              ? _cupertinoSearchPath(l10n, setting)
                              : isWindowsDesktop
                              ? _windowsSettingsSearchPath(
                                  l10n,
                                  setting.destination,
                                )
                              : _settingsSearchPath(l10n, setting.destination),
                          onTap: () => Navigator.of(context).pop(setting),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: const [],
    );
  }
}

/// A stable local index of settings that can be reached from the search UI.
/// The index is deliberately declared rather than inferred from widgets so
/// translations and routes remain explicit as settings evolve.
class _SettingsSearchEntry {
  const _SettingsSearchEntry({
    required this.id,
    required this.destination,
    required this.title,
    this.keywords = const [],
    this.supportedOnWindows = true,
    this.androidOnly = false,
    this.cupertinoOnly = false,
    this.materialOnly = false,
  });

  final String id;
  final _SettingsDestination destination;
  final String title;
  final List<String> keywords;
  final bool supportedOnWindows;
  final bool androidOnly;
  final bool cupertinoOnly;
  final bool materialOnly;

  _MobileSettingsPage get mobilePage => switch (id) {
    'app-language' ||
    'privacy' ||
    'retention' ||
    'auto-open-last-library' ||
    'proxy' ||
    'http2' ||
    'trusted-certificates' ||
    'ignore-invalid-certificates' => _MobileSettingsPage.general,
    'home-widgets' => _MobileSettingsPage.components,
    'moviepilot' => _MobileSettingsPage.moviePilot,
    'tmdb' => _MobileSettingsPage.tmdb,
    'ai-subtitle' => _MobileSettingsPage.translation,
    'audio-language' => _MobileSettingsPage.audio,
    'media-data-cache' ||
    'image-cache-limit' ||
    'clear-image-cache' => _MobileSettingsPage.cache,
    'cupertino-bottom-bar' || 'motion' => _MobileSettingsPage.theme,
    _ => switch (destination) {
      _SettingsDestination.appearance => _MobileSettingsPage.theme,
      _SettingsDestination.layout ||
      _SettingsDestination.library => _MobileSettingsPage.display,
      _SettingsDestination.picture ||
      _SettingsDestination.interaction => _MobileSettingsPage.gestures,
      _SettingsDestination.tracks => _MobileSettingsPage.subtitles,
      _SettingsDestination.danmaku => _MobileSettingsPage.danmaku,
      _SettingsDestination.sync => _MobileSettingsPage.sync,
      _SettingsDestination.data => _MobileSettingsPage.downloads,
      _SettingsDestination.backup => _MobileSettingsPage.backup,
      _SettingsDestination.diagnostics ||
      _SettingsDestination.about => _MobileSettingsPage.about,
      _SettingsDestination.player ||
      _SettingsDestination.playback ||
      _SettingsDestination.streaming ||
      _SettingsDestination.mpv ||
      _SettingsDestination.exoPlayer ||
      _SettingsDestination.experiments => _MobileSettingsPage.playback,
    },
  };

  bool matches(CoveLocalizations l10n, String needle) {
    if (needle.isEmpty) return true;
    return [
      l10n.text(title),
      ...keywords,
    ].join(' ').toLowerCase().contains(needle);
  }
}

const _windowsSearchEntries = <_SettingsSearchEntry>[
  _SettingsSearchEntry(
    id: 'mpv-smooth',
    destination: _SettingsDestination.mpv,
    title: 'MPV Smooth 平滑插帧',
    keywords: ['smooth', '插帧', '帧混合'],
  ),
  _SettingsSearchEntry(
    id: 'trusted-certificates',
    destination: _SettingsDestination.experiments,
    title: '已信任的自签证书',
    keywords: ['NAS', '指纹', '撤销', 'TLS'],
  ),
  _SettingsSearchEntry(
    id: 'custom-font',
    destination: _SettingsDestination.appearance,
    title: '自定义字体',
    keywords: ['应用字体 TTF OTF TTC'],
  ),
  _SettingsSearchEntry(
    id: 'page-background',
    destination: _SettingsDestination.appearance,
    title: '页面背景',
    keywords: ['默认颜色 背景图 动态颜色'],
  ),
  _SettingsSearchEntry(
    id: 'remember-quality',
    destination: _SettingsDestination.player,
    title: '记住视频画质',
    keywords: ['记住画质'],
  ),
  _SettingsSearchEntry(
    id: 'engine-fallback',
    destination: _SettingsDestination.player,
    title: '自动切换内核',
    keywords: ['兜底内核 MPV MDK'],
  ),
  _SettingsSearchEntry(
    id: 'episode-panel',
    destination: _SettingsDestination.player,
    title: '选集展示方式',
    keywords: ['选集面板位置 底部 右侧'],
  ),
  _SettingsSearchEntry(
    id: 'custom-buttons',
    destination: _SettingsDestination.player,
    title: '自定义按钮',
    keywords: ['按钮布局 播放控制'],
  ),
  _SettingsSearchEntry(
    id: 'volume-gain',
    destination: _SettingsDestination.player,
    title: '音量增强',
    keywords: ['MPV 增益 dB'],
  ),
  _SettingsSearchEntry(
    id: 'mpv-reconnect',
    destination: _SettingsDestination.mpv,
    title: '弱网断流自动重连',
    keywords: ['MPV 弱网重连'],
  ),
  _SettingsSearchEntry(
    id: 'mpv-dolby',
    destination: _SettingsDestination.mpv,
    title: '杜比视界修正',
    keywords: ['MPV Dolby Vision'],
  ),
  _SettingsSearchEntry(
    id: 'cache-center',
    destination: _SettingsDestination.library,
    title: '分类缓存管理',
    keywords: ['缓存中心 分类清理'],
  ),
  _SettingsSearchEntry(
    id: 'danmaku-filter',
    destination: _SettingsDestination.danmaku,
    title: '弹幕屏蔽词',
    keywords: ['屏蔽关键词 多行'],
  ),
  _SettingsSearchEntry(
    id: 'danmaku-order',
    destination: _SettingsDestination.danmaku,
    title: '弹幕来源顺序',
    keywords: ['来源排序 本地 服务器 API'],
  ),
  _SettingsSearchEntry(
    id: 'mdk-seek',
    destination: _SettingsDestination.player,
    title: 'MDK 定位方式',
    keywords: ['MDK 参数'],
  ),
];

const _settingsSearchEntries = <_SettingsSearchEntry>[
  _SettingsSearchEntry(
    id: 'webhook',
    destination: _SettingsDestination.sync,
    title: '订阅 Webhook',
    keywords: ['Sonarr Radarr n8n Overseerr Jellyseerr Telegram'],
  ),
  _SettingsSearchEntry(
    id: 'external-source-scope',
    destination: _SettingsDestination.playback,
    title: '跨服找源范围',
    keywords: ['白名单 优先顺序'],
  ),
  _SettingsSearchEntry(
    id: 'external-source-limit',
    destination: _SettingsDestination.playback,
    title: '最大搜源服务器数',
    keywords: ['并发 找源'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-presets',
    destination: _SettingsDestination.tracks,
    title: '字幕场景预设',
    keywords: ['双语预览 影院经典 暗房暖黄 柔光黑底 高对比度 柔和极简'],
  ),
  _SettingsSearchEntry(
    id: 'gesture-seek',
    destination: _SettingsDestination.interaction,
    title: '快进灵敏度',
    keywords: ['上滑取消'],
  ),
  _SettingsSearchEntry(
    id: 'gesture-level',
    destination: _SettingsDestination.interaction,
    title: '亮度/音量灵敏度',
    keywords: ['手势'],
    androidOnly: true,
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-parallel',
    destination: _SettingsDestination.data,
    title: '最大同时下载数',
    keywords: ['并发下载'],
    androidOnly: true,
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'server-mask',
    destination: _SettingsDestination.library,
    title: '服务器隐私展示模式',
    keywords: ['隐藏账号 线路 备注'],
  ),
  _SettingsSearchEntry(
    id: 'hero-style',
    destination: _SettingsDestination.library,
    title: '详情页背景图源',
    keywords: ['竖版海报模糊背景'],
  ),
  _SettingsSearchEntry(
    id: 'hero-tmdb',
    destination: _SettingsDestination.library,
    title: '详情页优先 TMDB 图片',
    keywords: ['剧照 背景图'],
  ),
  _SettingsSearchEntry(
    id: 'play-link',
    destination: _SettingsDestination.about,
    title: '外部调用（URL Scheme）',
    keywords: ['x-callback-url'],
    androidOnly: true,
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'retention',
    destination: _SettingsDestination.library,
    title: '保号提醒',
    keywords: ['保号', '周期'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'privacy',
    destination: _SettingsDestination.data,
    title: '隐私',
    keywords: ['隐藏空间', 'pin', '生物识别', '自动锁定', '锁定', '隐藏服务器', '无痕播放', '立即锁定'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'moviepilot',
    destination: _SettingsDestination.sync,
    title: 'MoviePilot',
    keywords: ['moviepilot', '订阅'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'tmdb',
    destination: _SettingsDestination.sync,
    title: 'TMDB',
    keywords: ['tmdb', '元数据', '密钥', 'API 地址', '图片地址', '重置为默认'],
  ),
  _SettingsSearchEntry(
    id: 'ai-subtitle',
    destination: _SettingsDestination.sync,
    title: 'AI 翻译',
    keywords: ['AI 字幕翻译', 'ai字幕', '字幕翻译', '多服务', '独立密钥'],
  ),
  _SettingsSearchEntry(
    id: 'intro',
    destination: _SettingsDestination.playback,
    title: '片头片尾跳过',
    keywords: ['theintrodb', 'introdb'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'pip',
    destination: _SettingsDestination.interaction,
    title: '画中画、快进快退',
    keywords: ['后台播放'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'toolbar',
    destination: _SettingsDestination.interaction,
    title: '控制栏',
    keywords: ['横屏播放器布局', '技术摘要'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'thumbnail',
    destination: _SettingsDestination.interaction,
    title: '进度条缩略图',
    keywords: ['抓帧', '实时抓帧'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'year-match',
    destination: _SettingsDestination.danmaku,
    title: '弹幕年份匹配',
    keywords: ['按年份匹配'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'badges',
    destination: _SettingsDestination.layout,
    title: '徽章',
    keywords: ['媒体徽章包', '无界字标', '线性图徽', '流光色阶', '本地 JSON ZIP'],
  ),
  _SettingsSearchEntry(
    id: 'home-widgets',
    destination: _SettingsDestination.layout,
    title: '组件',
    keywords: ['首页', '页面管理', '片单广场', 'forward'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'glass',
    destination: _SettingsDestination.appearance,
    title: '液态玻璃',
    keywords: ['背景', '视觉效果'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'player-picture',
    destination: _SettingsDestination.picture,
    title: '画面方向',
    keywords: ['picture', 'orientation', 'resize', '画面', '方向', '缩放'],
  ),
  _SettingsSearchEntry(
    id: 'player-interaction',
    destination: _SettingsDestination.interaction,
    title: '手势',
    keywords: [
      'gesture',
      'seek',
      'double tap',
      '手势',
      '定位',
      '双击',
      '自定义按钮',
      '长按',
      '慢速',
      '快进',
      '快退',
      '截图',
      '锁定',
      '按钮布局',
    ],
  ),
  _SettingsSearchEntry(
    id: 'proxy',
    destination: _SettingsDestination.streaming,
    title: '网络代理',
    keywords: ['proxy', 'socks5', '全局代理'],
  ),
  _SettingsSearchEntry(
    id: 'player-network',
    destination: _SettingsDestination.streaming,
    title: '缓冲及码率',
    keywords: ['network', 'bitrate', 'buffer', '网络', '码率', '蜂窝', '预缓冲'],
  ),
  _SettingsSearchEntry(
    id: 'mpv-smooth',
    destination: _SettingsDestination.mpv,
    title: 'MPV Smooth 平滑插帧',
    keywords: ['smooth', '插帧', '帧混合'],
  ),
  _SettingsSearchEntry(
    id: 'player-mpv',
    destination: _SettingsDestination.mpv,
    title: 'MPV 设置',
    keywords: ['mpv', 'anime4k', 'shader'],
  ),
  _SettingsSearchEntry(
    id: 'player-exoplayer',
    destination: _SettingsDestination.exoPlayer,
    title: 'ExoPlayer 设置',
    keywords: [
      'exoplayer',
      'media3',
      'android',
      '杜比视界',
      'dolby vision',
      'hdr10+',
      'hlg',
      'ffmpeg',
      'AI 插帧',
      'rife',
      'onnx',
    ],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'player-experiments',
    destination: _SettingsDestination.experiments,
    title: '实验室',
    keywords: ['experiment', '实验'],
  ),
  _SettingsSearchEntry(
    id: 'http2',
    destination: _SettingsDestination.experiments,
    title: '启用 HTTP/2',
    keywords: ['http2', 'http/2', '网络'],
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'impeller',
    destination: _SettingsDestination.experiments,
    title: 'Impeller 渲染引擎',
    keywords: ['impeller', 'rendering', '渲染'],
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'theme-mode',
    destination: _SettingsDestination.appearance,
    title: '主题模式',
    keywords: ['theme', 'light', 'dark', 'system', '浅色', '深色'],
  ),
  _SettingsSearchEntry(
    id: 'accent-color',
    destination: _SettingsDestination.appearance,
    title: '应用强调色',
    keywords: ['accent', 'color', 'palette', '颜色', '色板'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'amoled',
    destination: _SettingsDestination.appearance,
    title: 'AMOLED 深色模式',
    keywords: ['amoled', 'black', 'oled', '纯黑'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'app-language',
    destination: _SettingsDestination.appearance,
    title: '界面语言',
    keywords: ['language', 'locale', 'english', '中文', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'material-dynamic-color',
    destination: _SettingsDestination.appearance,
    title: '系统动态色（Monet）',
    keywords: ['monet', 'dynamic color', 'wallpaper', '动态色', '系统颜色', '壁纸'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'material-palette',
    destination: _SettingsDestination.appearance,
    title: '色彩风格',
    keywords: [
      'palette',
      'tonal spot',
      'fidelity',
      'vibrant',
      'color',
      '色板',
      '配色',
    ],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'color-spec',
    destination: _SettingsDestination.appearance,
    title: '色彩标准',
    keywords: ['color spec', 'material 2021', 'material 2025', '标准', '对比度'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'interface-scale',
    destination: _SettingsDestination.layout,
    title: '界面缩放',
    keywords: ['比例', '缩放'],
  ),
  _SettingsSearchEntry(
    id: 'font-scale',
    destination: _SettingsDestination.layout,
    title: '字体大小',
    keywords: ['font', 'text', '字体', '文字'],
  ),
  _SettingsSearchEntry(
    id: 'poster-size',
    destination: _SettingsDestination.layout,
    title: '海报大小',
    keywords: ['poster', 'cover', '海报', '封面'],
  ),
  _SettingsSearchEntry(
    id: 'list-density',
    destination: _SettingsDestination.layout,
    title: '列表密度',
    keywords: ['density', 'compact', '列表', '紧凑'],
  ),
  _SettingsSearchEntry(
    id: 'auto-open-last-library',
    destination: _SettingsDestination.library,
    title: '启动页',
    keywords: ['last library', 'startup', 'open library', '上次媒体库', '启动', '媒体库'],
  ),
  _SettingsSearchEntry(
    id: 'navigation-layout',
    destination: _SettingsDestination.layout,
    title: '导航布局',
    keywords: ['navigation', 'bottom bar', 'side rail', '底栏', '侧栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'bottom-navigation-style',
    destination: _SettingsDestination.layout,
    title: '底栏样式',
    keywords: ['floating', 'navigation', '悬浮', '底栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'auto-hide-bottom-dock',
    destination: _SettingsDestination.layout,
    title: '自动隐藏底栏',
    keywords: ['dock', 'auto hide', 'navigation', '自动隐藏', '底部', '底栏'],
    supportedOnWindows: false,
    materialOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'cupertino-bottom-bar',
    destination: _SettingsDestination.layout,
    title: '底栏行为',
    keywords: ['bottom bar', 'navigation', '底栏', '滚动隐藏', '折叠'],
    androidOnly: true,
    cupertinoOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'motion',
    destination: _SettingsDestination.layout,
    title: '页面动效',
    keywords: ['motion', 'animation', '动效', '动画'],
  ),
  _SettingsSearchEntry(
    id: 'image-quality',
    destination: _SettingsDestination.library,
    title: '图片质量',
    keywords: ['image', 'quality', '图片', '封面', '流量'],
  ),
  _SettingsSearchEntry(
    id: 'carousel-exclusion',
    destination: _SettingsDestination.library,
    title: '轮播排除项',
    keywords: ['carousel', '轮播', '排除'],
  ),
  _SettingsSearchEntry(
    id: 'search-history',
    destination: _SettingsDestination.library,
    title: '保存搜索历史',
    keywords: ['search', 'history', '搜索', '历史'],
  ),
  _SettingsSearchEntry(
    id: 'search-technical-tags',
    destination: _SettingsDestination.library,
    title: '搜索结果显示媒体技术标签',
    keywords: ['search', '标签', '搜索', '媒体'],
  ),
  _SettingsSearchEntry(
    id: 'media-data-cache',
    destination: _SettingsDestination.library,
    title: '媒体数据缓存',
    keywords: ['cache', '数据', '缓存', '分类清理', '翻译缓存', '弹幕缓存', '缩略图'],
  ),
  _SettingsSearchEntry(
    id: 'image-cache-limit',
    destination: _SettingsDestination.library,
    title: '图片缓存上限',
    keywords: ['cache', 'storage', '缓存', '容量'],
  ),
  _SettingsSearchEntry(
    id: 'clear-image-cache',
    destination: _SettingsDestination.library,
    title: '清除图片缓存',
    keywords: ['clear', 'cache', '清理', '缓存'],
  ),
  _SettingsSearchEntry(
    id: 'disc-launch',
    destination: _SettingsDestination.playback,
    title: '光盘进出仓动效',
    keywords: ['光盘', '进仓', '出仓', '开播动效', '转场'],
  ),
  _SettingsSearchEntry(
    id: 'rolling-duration',
    destination: _SettingsDestination.playback,
    title: '进度时间滚动数字',
    keywords: ['进度', '时间', '滚动', '数字'],
  ),
  _SettingsSearchEntry(
    id: 'auto-play-next',
    destination: _SettingsDestination.playback,
    title: '自动连播',
    keywords: ['autoplay', 'next', '连播', '下一集'],
  ),
  _SettingsSearchEntry(
    id: 'danmaku',
    destination: _SettingsDestination.danmaku,
    title: '弹幕',
    keywords: [
      'danmaku',
      'comment',
      'barrage',
      '弹幕',
      '评论',
      '来源顺序',
      '短视频',
      '跳过匹配',
    ],
  ),
  _SettingsSearchEntry(
    id: 'danmaku-api',
    destination: _SettingsDestination.danmaku,
    title: '弹幕 API URL',
    keywords: ['danmu api', 'danmaku api', 'url', '弹幕', '接口', '地址'],
  ),
  _SettingsSearchEntry(
    id: 'auto-skip-intro',
    destination: _SettingsDestination.playback,
    title: '片头策略',
    keywords: ['intro', 'skip', '片头', '跳过', '自动跳过'],
  ),
  _SettingsSearchEntry(
    id: 'auto-skip-outro',
    destination: _SettingsDestination.playback,
    title: '片尾策略',
    keywords: ['outro', 'skip', '片尾', '跳过', '自动跳过'],
  ),
  _SettingsSearchEntry(
    id: 'default-speed',
    destination: _SettingsDestination.playback,
    title: '默认倍速',
    keywords: ['speed', 'playback speed', '倍速'],
  ),
  _SettingsSearchEntry(
    id: 'long-press-speed',
    destination: _SettingsDestination.interaction,
    title: '长按临时倍速',
    keywords: ['long press', 'speed', '长按', '倍速'],
  ),
  _SettingsSearchEntry(
    id: 'resize-mode',
    destination: _SettingsDestination.picture,
    title: '默认画面缩放',
    keywords: ['resize', 'aspect', 'zoom', '画面', '缩放'],
  ),
  _SettingsSearchEntry(
    id: 'seek-step',
    destination: _SettingsDestination.interaction,
    title: '双击快进/快退',
    keywords: ['seek', 'rewind', 'forward', '快进', '快退'],
  ),
  _SettingsSearchEntry(
    id: 'seek-mode',
    destination: _SettingsDestination.interaction,
    title: '拖动定位',
    keywords: ['seek', 'scrub', '定位', '拖动'],
  ),
  _SettingsSearchEntry(
    id: 'rewind-seconds',
    destination: _SettingsDestination.interaction,
    title: '快退秒数',
    keywords: ['seek', 'rewind', 'seconds', '控制栏', '快退'],
  ),
  _SettingsSearchEntry(
    id: 'forward-seconds',
    destination: _SettingsDestination.interaction,
    title: '快进秒数',
    keywords: ['seek', 'forward', 'seconds', '控制栏', '快进'],
  ),
  _SettingsSearchEntry(
    id: 'overlay-duration',
    destination: _SettingsDestination.interaction,
    title: '控制栏停留时间',
    keywords: ['controls', 'overlay', 'timeout', '控制栏', '常驻', '不自动隐藏', 'never hide'],
  ),
  _SettingsSearchEntry(
    id: 'player-status-bar',
    destination: _SettingsDestination.interaction,
    title: '常显系统状态栏',
    keywords: ['状态栏', 'status bar', '时间', '电量', '播放页'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'audio-language',
    destination: _SettingsDestination.tracks,
    title: '默认音频语言',
    keywords: ['audio', 'track', 'language', '音频', '音轨', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-language',
    destination: _SettingsDestination.tracks,
    title: '默认字幕语言',
    keywords: ['subtitle', 'language', '字幕', '语言'],
  ),
  _SettingsSearchEntry(
    id: 'ass-mode',
    destination: _SettingsDestination.tracks,
    title: 'Exo 特效字幕渲染模式',
    keywords: ['ASS', 'OpenGL', 'Canvas', '字幕'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'ass-limit',
    destination: _SettingsDestination.tracks,
    title: '特效字幕渲染上限',
    keywords: ['ASS', 'OpenGL', 'Canvas', '字幕'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'mpv-reset-compat',
    destination: _SettingsDestination.mpv,
    title: '重置本机解码兼容记录',
    keywords: ['MPV', '硬解', '兼容'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'subtitle-size',
    destination: _SettingsDestination.tracks,
    title: '字幕大小',
    keywords: ['subtitle', 'font', '字幕', '大小'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-position',
    destination: _SettingsDestination.tracks,
    title: '字幕位置',
    keywords: ['subtitle', 'position', '字幕', '位置'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-color',
    destination: _SettingsDestination.tracks,
    title: '字幕颜色',
    keywords: ['subtitle', 'color', '字幕', '颜色'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-opacity',
    destination: _SettingsDestination.tracks,
    title: '字幕透明度',
    keywords: ['subtitle', 'opacity', 'alpha', '字幕', '透明度'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-outline',
    destination: _SettingsDestination.tracks,
    title: '字幕描边',
    keywords: ['subtitle', 'outline', 'border', '字幕', '描边'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-shadow',
    destination: _SettingsDestination.tracks,
    title: '字幕阴影',
    keywords: ['subtitle', 'shadow', '字幕', '阴影'],
  ),
  _SettingsSearchEntry(
    id: 'subtitle-delay',
    destination: _SettingsDestination.mpv,
    title: '字幕延迟',
    keywords: ['subtitle', 'delay', 'mpv', '字幕', '延迟'],
  ),
  _SettingsSearchEntry(
    id: 'device-capabilities',
    destination: _SettingsDestination.player,
    title: '设备播放能力体检',
    keywords: ['硬解', 'Vulkan', 'RIFE', '推荐设置'],
    androidOnly: true,
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'player-engine',
    destination: _SettingsDestination.player,
    title: '播放内核',
    keywords: ['engine', 'mpv', 'mdk', 'exoplayer', '内核'],
  ),
  _SettingsSearchEntry(
    id: 'mpv-buffer-preset',
    destination: _SettingsDestination.mpv,
    title: 'MPV 缓冲预设',
    keywords: ['mpv', 'buffer', 'cache', '缓冲'],
  ),
  _SettingsSearchEntry(
    id: 'exo-p5-rpu',
    destination: _SettingsDestination.exoPlayer,
    title: 'DV P5 GPU 兼容渲染',
    keywords: ['Dolby Vision', '杜比视界', 'OpenGL', 'RPU'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'exo-buffer-preset',
    destination: _SettingsDestination.exoPlayer,
    title: 'ExoPlayer 缓冲预设',
    keywords: ['exoplayer', 'media3', 'buffer', 'cache', '缓冲'],
    supportedOnWindows: false,
    androidOnly: true,
  ),
  _SettingsSearchEntry(
    id: 'playback-version-preference',
    destination: _SettingsDestination.playback,
    title: '优先视频质量',
    keywords: [
      'version',
      'quality',
      '自动切换内核',
      '选集展示方式',
      '首选版本',
      'direct play',
      'media source',
      '版本',
      '质量',
      '直放',
    ],
  ),
  _SettingsSearchEntry(
    id: 'wifi-bitrate',
    destination: _SettingsDestination.streaming,
    title: 'Wi-Fi 最大码率',
    keywords: ['wifi', 'bitrate', 'network', '码率', '网络'],
  ),
  _SettingsSearchEntry(
    id: 'mobile-bitrate',
    destination: _SettingsDestination.streaming,
    title: '移动网络最大码率',
    keywords: ['mobile', 'cellular', 'bitrate', '网络', '码率'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'anime4k',
    destination: _SettingsDestination.mpv,
    title: '画质增强',
    keywords: ['anime4k', 'shader', '画质', 'fsr1', '锐化', '动漫增强'],
  ),
  _SettingsSearchEntry(
    id: 'downloads',
    destination: _SettingsDestination.data,
    title: '离线下载',
    keywords: ['offline', 'download', '离线', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-next',
    androidOnly: true,
    destination: _SettingsDestination.data,
    title: '自动下载下一集',
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-limit',
    destination: _SettingsDestination.data,
    title: '离线下载容量上限',
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-network',
    destination: _SettingsDestination.data,
    title: '允许移动网络下载',
    keywords: ['wifi', 'wi-fi', 'network', 'mobile', '下载网络', '流量', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'offline-download-storage-reserve',
    destination: _SettingsDestination.data,
    title: '下载保留空间',
    keywords: ['storage', 'space', 'reserve', '空间', '存储', '下载'],
    supportedOnWindows: false,
  ),
  _SettingsSearchEntry(
    id: 'trusted-certificates',
    destination: _SettingsDestination.experiments,
    title: '已信任的自签证书',
    keywords: ['NAS', '指纹', '撤销', 'TLS'],
  ),
  _SettingsSearchEntry(
    id: 'ignore-invalid-certificates',
    destination: _SettingsDestination.experiments,
    title: 'MPV 忽略 SSL 证书错误',
    keywords: ['ssl', 'tls', 'certificate', 'https', 'webdav', '证书', '安全'],
  ),
  _SettingsSearchEntry(
    id: 'backup',
    destination: _SettingsDestination.backup,
    title: '备份',
    keywords: ['backup', 'restore', 'webdav', '备份', '恢复'],
  ),
  _SettingsSearchEntry(
    id: 'trakt-sync',
    destination: _SettingsDestination.sync,
    title: '同步',
    keywords: [
      '观影',
      '追番',
      'sync',
      'trakt',
      'ducklog',
      'simkl',
      'WeTrakr',
      '追剧同步',
      'bangumi',
      'anilist',
      '同步',
      '已看',
      '账户',
      '追剧日历',
    ],
  ),
  _SettingsSearchEntry(
    id: 'diagnostics-center',
    destination: _SettingsDestination.diagnostics,
    title: '诊断',
    keywords: [
      'debug',
      'crash',
      'diagnostics',
      'sentry',
      '日志',
      '崩溃',
      '闪退',
      '诊断',
    ],
  ),
  _SettingsSearchEntry(
    id: 'about',
    destination: _SettingsDestination.about,
    title: '关于',
    keywords: ['about', 'version', 'license', '关于', '版本', '许可'],
  ),
];

String _maxBitrateLabel(int value) => '$value Mbps';

String _cacheSizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _trackLanguageLabel(TrackLanguagePreference value) => switch (value) {
  TrackLanguagePreference.system => '跟随媒体/系统默认',
  TrackLanguagePreference.chinese => '中文',
  TrackLanguagePreference.english => '英语',
  TrackLanguagePreference.japanese => '日语',
  TrackLanguagePreference.korean => '韩语',
};

List<CoveSettingsChoice<SubtitleAssOverride>> _assOverrideChoices(
  BuildContext context,
) => [
  CoveSettingsChoice(
    value: SubtitleAssOverride.no,
    label: context.l10n.text('保留原样'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.yes,
    label: context.l10n.text('应用用户样式'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.scale,
    label: context.l10n.text('只覆盖字号'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.force,
    label: context.l10n.text('强制用户样式'),
  ),
  CoveSettingsChoice(
    value: SubtitleAssOverride.strip,
    label: context.l10n.text('移除内嵌样式'),
  ),
];

String _subtitleDelayLabel(int value) =>
    value == 0 ? '0 ms' : '${value > 0 ? '+' : ''}$value ms';

String _subtitleColorLabel(int value) => switch (value) {
  0xFFFFFFFF => '白色',
  0xFFFFFF00 => '黄色',
  0xFF00FFFF => '青色',
  0xFF00FF00 => '绿色',
  0xFFFF80AB => '粉色',
  _ => '#${(value & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}',
};

String _defaultOrientationLabel(PlayerDefaultOrientation value) =>
    switch (value) {
      PlayerDefaultOrientation.landscape => '固定横屏',
      PlayerDefaultOrientation.sensorLandscape => '传感器横屏',
      PlayerDefaultOrientation.portrait => '固定竖屏',
      PlayerDefaultOrientation.sensorPortrait => '传感器竖屏',
      PlayerDefaultOrientation.sensor => '传感器方向',
      PlayerDefaultOrientation.video => '跟随视频方向',
    };
