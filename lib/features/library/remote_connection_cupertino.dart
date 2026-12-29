part of 'remote_media_page.dart';
class _CupertinoRemoteConnectionPage extends StatefulWidget {
  const _CupertinoRemoteConnectionPage({
    required this.protocol,
    this.initialValue,
  });

  final RemoteMediaProtocol protocol;
  final RemoteMediaConnection? initialValue;

  @override
  State<_CupertinoRemoteConnectionPage> createState() =>
      _CupertinoRemoteConnectionPageState();
}

class _CupertinoRemoteConnectionPageState
    extends State<_CupertinoRemoteConnectionPage> {
  late final TextEditingController _name;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _domain;
  late final TextEditingController _root;
  var _showPassword = false;

  bool get _isWebDav => widget.protocol == RemoteMediaProtocol.webDav;
  bool get _isSmb => widget.protocol == RemoteMediaProtocol.smb;

  String get _protocolTitle => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => 'WebDAV',
    RemoteMediaProtocol.smb => 'SMB',
    _ => throw UnsupportedError(widget.protocol.name),
  };

  Color get _protocolTint => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => CupertinoColors.systemGreen,
    RemoteMediaProtocol.smb => CupertinoColors.systemPink,
    _ => throw UnsupportedError(widget.protocol.name),
  };

  IconData get _protocolIcon => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => CupertinoIcons.globe,
    RemoteMediaProtocol.smb => CupertinoIcons.desktopcomputer,
    _ => throw UnsupportedError(widget.protocol.name),
  };

  @override
  void initState() {
    super.initState();
    final value = widget.initialValue;
    _name = TextEditingController(text: value?.name ?? '');
    _endpoint = TextEditingController(text: value?.endpoint ?? '');
    _username = TextEditingController(text: value?.username ?? '');
    _password = TextEditingController(text: value?.password ?? '');
    _domain = TextEditingController(text: value?.domain ?? '');
    _root = TextEditingController(text: value?.rootPath ?? '/');
  }

  @override
  void dispose() {
    _name.dispose();
    _endpoint.dispose();
    _username.dispose();
    _password.dispose();
    _domain.dispose();
    _root.dispose();
    super.dispose();
  }

  void _save() {
    late RemoteMediaConnection connection;
    try {
      connection = RemoteMediaConnection(
        id: widget.initialValue?.id,
        protocol: widget.protocol,
        name: _name.text,
        endpoint: _endpoint.text,
        username: _username.text.trim(),
        password: _password.text,
        domain: _isSmb ? _domain.text.trim() : '',
        port: 445,
        rootPath: _isWebDav ? '/' : _root.text,
      );
      if (_isSmb) connection.normalizedSmbRoot;
    } on Object {
      showCoveFeedback(
        context,
        context.l10n.text(
          _isWebDav
              ? '请输入有效的 HTTP(S) WebDAV 根地址和名称'
              : '请输入有效的 SMB 主机、共享根目录和名称',
        ),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (mounted) Navigator.of(context).pop(connection);
  }

  Widget _textRow({
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    TextInputAction textInputAction = TextInputAction.next,
    Widget? suffix,
    ValueChanged<String>? onSubmitted,
  }) => CoveCupertinoInsetFieldRow(
    label: label,
    child: CupertinoTextField(
      controller: controller,
      cursorOpacityAnimates: false,
      placeholder: placeholder,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: null,
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(context),
      suffix: suffix,
    ),
  );

  Widget _divider(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Container(
      height: .5,
      color: CoveCupertinoColors.hairline(context),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final title = '${widget.initialValue == null ? '添加' : '编辑'} $_protocolTitle';
    final tint = CupertinoDynamicColor.resolve(_protocolTint, context);
    final accent = CoveCupertinoColors.controlAccent(context);
    return CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  CoveCupertinoTokens.pageTopInset,
                  CoveCupertinoTokens.pageHorizontalInset,
                  8,
                ),
                child: SizedBox(
                  height: CoveCupertinoTokens.controlSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        text.text(title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.navigationTitle(context),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: CupertinoButton(
                          minimumSize: const Size.square(
                            CoveCupertinoTokens.controlSize,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => Navigator.of(context).pop(),
                          foregroundColor: CoveCupertinoColors.primaryText(context),
                          child: const CoveCupertinoFloatingSurface(
                            shape: BoxShape.circle,
                            child: SizedBox.square(
                              dimension: CoveCupertinoTokens.controlSize,
                              child: Center(
                                child: Icon(
                                  CupertinoIcons.back,
                                  size: CoveCupertinoTokens.controlIconSize,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: CupertinoButton(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          color: accent,
                          borderRadius: BorderRadius.circular(999),
                          onPressed: _save,
                          child: Text(
                            text.text('保存'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    10,
                    CoveCupertinoTokens.pageHorizontalInset,
                    MediaQuery.viewInsetsOf(context).bottom +
                        MediaQuery.paddingOf(context).bottom +
                        28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: Icon(_protocolIcon, color: tint, size: 28),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _protocolTitle,
                              style: CoveCupertinoTypography.sectionTitle(
                                context,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      CoveCupertinoGroupedSurface(
                        child: Column(
                          children: [
                            _textRow(
                              label: text.text('名称'),
                              controller: _name,
                              placeholder: text.text('家庭媒体库'),
                            ),
                            _divider(context),
                            _textRow(
                              label: text.text(_isWebDav ? '根地址' : '主机'),
                              controller: _endpoint,
                              placeholder: _isWebDav
                                  ? 'https://dav.example.com/media/'
                                  : 'nas.local',
                              keyboardType: _isSmb
                                  ? TextInputType.text
                                  : TextInputType.url,
                            ),
                            if (!_isWebDav) ...[
                              _divider(context),
                              _textRow(
                                label: text.text(
                                  '共享目录',
                                ),
                                controller: _root,
                                placeholder: '/media',
                              ),
                            ],
                            if (_isSmb) ...[
                              _divider(context),
                              _textRow(
                                label: text.text('域'),
                                controller: _domain,
                                placeholder: text.text('可选'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      CoveCupertinoGroupedSurface(
                        child: Column(
                          children: [
                            _textRow(
                              label: text.text('用户名'),
                              controller: _username,
                              placeholder: text.text('可选'),
                            ),
                            _divider(context),
                            _textRow(
                              label: text.text('密码'),
                              controller: _password,
                              placeholder: text.text('可选'),
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _save(),
                              suffix: CupertinoButton(
                                minimumSize: const Size.square(32),
                                padding: EdgeInsets.zero,
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                                child: Icon(
                                  _showPassword
                                      ? CupertinoIcons.eye_slash
                                      : CupertinoIcons.eye,
                                  size: 19,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isSmb) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            text.text('SMB 当前固定使用标准端口 445'),
                            style: CoveCupertinoTypography.metadata(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
