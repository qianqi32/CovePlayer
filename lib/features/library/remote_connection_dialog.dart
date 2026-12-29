part of 'remote_media_page.dart';

class _RemoteConnectionDialog extends StatefulWidget {
  const _RemoteConnectionDialog({required this.protocol, this.initialValue});

  final RemoteMediaProtocol protocol;
  final RemoteMediaConnection? initialValue;

  @override
  State<_RemoteConnectionDialog> createState() =>
      _RemoteConnectionDialogState();
}

class _RemoteConnectionDialogState extends State<_RemoteConnectionDialog> {
  late final TextEditingController _name;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _domain;
  late final TextEditingController _root;
  var _showPassword = false;
  String? _error;

  bool get _isWebDav => widget.protocol == RemoteMediaProtocol.webDav;
  bool get _isSmb => widget.protocol == RemoteMediaProtocol.smb;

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
      if (widget.protocol == RemoteMediaProtocol.alist) {
        connection.normalizedAlistRoot;
      }
    } on Object {
      setState(
        () => _error = context.l10n.text(
          _isWebDav
              ? '请输入有效的 HTTP(S) WebDAV 根地址和名称'
              : _isSmb
              ? '请输入有效的 SMB 主机、共享根目录和名称'
              : '请输入有效的 AList 地址、根目录和名称',
        ),
      );
      return;
    }
    if (mounted) Navigator.of(context).pop(connection);
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text(
      context.l10n.text(
        '${widget.initialValue == null ? '添加' : '编辑'} '
        '${_isWebDav
            ? 'WebDAV'
            : _isSmb
            ? 'SMB'
            : 'AList'}',
      ),
    ),
    constraints: const BoxConstraints(maxWidth: 520),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 520),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveTextField(
              controller: _name,
              label: context.l10n.text('名称'),
              placeholder: context.l10n.text('家庭媒体库'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _endpoint,
              label: _isWebDav
                  ? 'WebDAV 根地址'
                  : _isSmb
                  ? 'SMB 主机'
                  : 'AList 地址',
              placeholder: _isSmb ? 'nas.local' : 'https://example.com/',
              keyboardType: _isSmb ? TextInputType.text : TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
            if (!_isWebDav) ...[
              const SizedBox(height: 12),
              CoveTextField(
                controller: _root,
                label: context.l10n.text('共享根目录'),
                placeholder: '/media',
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
              ),
            ],
            if (_isSmb) ...[
              const SizedBox(height: 12),
              CoveTextField(
                controller: _domain,
                label: context.l10n.text('域（可选）'),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
              ),
            ],
            const SizedBox(height: 12),
            CoveTextField(
              controller: _username,
              label: context.l10n.text('用户名（可选）'),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _password,
              label: context.l10n.text('密码（可选）'),
              obscureText: !_showPassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              suffix: IconButton(
                tooltip: context.l10n.text(_showPassword ? '隐藏密码' : '显示密码'),
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            if (_isSmb) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.text('SMB 当前固定使用标准端口 445'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      CoveDialogAction(
        label: context.l10n.text('取消'),
        onPressed: () => Navigator.of(context).pop(),
      ),
      CoveDialogAction(
        label: context.l10n.text('保存'),
        onPressed: _save,
        tone: CoveButtonTone.filled,
      ),
    ],
  );
}
