part of 'server_routes_page.dart';

class _ManualRouteDialog extends StatefulWidget {
  const _ManualRouteDialog({
    required this.server,
    this.initial,
    this.cupertinoSheet = false,
  });

  final Server server;
  final EmbyDomainRoute? initial;
  final bool cupertinoSheet;

  @override
  State<_ManualRouteDialog> createState() => _ManualRouteDialogState();
}

class _ManualRouteDialogState extends State<_ManualRouteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _port = TextEditingController();
  final _path = TextEditingController();
  var _scheme = 'https';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) {
      final serverUri = Uri.tryParse(widget.server.originUrl);
      _scheme = serverUri?.scheme == 'http' ? 'http' : 'https';
      if (widget.cupertinoSheet) {
        _port.text = _scheme == 'https' ? '443' : '80';
      }
      return;
    }
    final uri = Uri.parse(initial.url);
    _scheme = uri.scheme == 'http' ? 'http' : 'https';
    _name.text = initial.name;
    _address.text = uri.host;
    _port.text = uri.hasPort ? '${uri.port}' : '';
    _path.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _port.dispose();
    _path.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final route = EmbyDomainRoutesRepository.manualRoute(
      name: _name.text,
      address: widget.cupertinoSheet
          ? '$_scheme://${_address.text.trim()}'
          : _address.text,
      port: _port.text,
      path: _path.text,
    );
    if (route == null) {
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u8bf7\u8f93\u5165\u6709\u6548\u7684\u670d\u52a1\u5668\u5730\u5740',
        ),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    Navigator.of(context).pop(route);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cupertinoSheet) return _buildCupertinoSheet(context);
    return CoveDialog(
      title: Text(
        context.l10n.text(
          widget.initial == null
              ? '\u624b\u52a8\u6dfb\u52a0\u7ebf\u8def'
              : '\u7f16\u8f91\u7ebf\u8def',
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoveTextFormField(
                controller: _name,
                label: context.l10n.text('\u7ebf\u8def\u540d\u79f0'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? context.l10n.text(
                        '\u8bf7\u8f93\u5165\u7ebf\u8def\u540d\u79f0',
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _address,
                keyboardType: TextInputType.url,
                autocorrect: false,
                label: context.l10n.text('\u670d\u52a1\u5668\u5730\u5740'),
                placeholder: 'emby.example.com',
                validator: (value) => value == null || value.trim().isEmpty
                    ? context.l10n.text(
                        '\u8bf7\u8f93\u5165\u670d\u52a1\u5668\u5730\u5740',
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _port,
                keyboardType: TextInputType.number,
                label: context.l10n.text('\u7aef\u53e3'),
                placeholder: '443',
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final port = int.tryParse(value.trim());
                  return port == null || port < 1 || port > 65535
                      ? context.l10n.text(
                          '\u8bf7\u8f93\u5165\u6709\u6548\u7aef\u53e3',
                        )
                      : null;
                },
              ),
              const SizedBox(height: 14),
              CoveTextFormField(
                controller: _path,
                autocorrect: false,
                label: context.l10n.text(
                  '\u8def\u5f84\uff08\u53ef\u9009\uff09',
                ),
                placeholder: 'emby',
              ),
            ],
          ),
        ),
      ),
      actions: [
        CoveDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          label: context.l10n.text('\u53d6\u6d88'),
        ),
        CoveDialogAction(
          onPressed: _submit,
          label: context.l10n.text(
            widget.initial == null ? '\u6dfb\u52a0' : '\u4fdd\u5b58',
          ),
          tone: CoveButtonTone.filled,
        ),
      ],
    );
  }

  Widget _buildCupertinoSheet(BuildContext context) {
    // The adaptive sheet already follows the keyboard and constrains its child.
    final height = (MediaQuery.sizeOf(context).height * .78)
        .clamp(0.0, 720.0)
        .toDouble();
    final editing = widget.initial != null;
    void changeScheme(bool value) => setState(() {
      final oldDefault = _scheme == 'https' ? '443' : '80';
      _scheme = value ? 'https' : 'http';
      if (_port.text.isEmpty || _port.text == oldDefault) {
        _port.text = value ? '443' : '80';
      }
    });

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: SizedBox(
        height: height,
        child: DefaultTextStyle(
          style: CupertinoTheme.of(context).textTheme.textStyle
              .copyWith(decoration: TextDecoration.none),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  14,
                  12,
                  12,
                ),
                child: Row(
                  children: [
                    _CupertinoServerAvatar(
                      server: widget.server,
                      size: CoveCupertinoTokens.controlSize,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.text(editing ? '编辑线路' : '添加线路'),
                            style: CoveCupertinoTypography.sectionTitle(
                              context,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.server.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CoveCupertinoTypography.status(context),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: context.l10n.text('关闭'),
                      child: CupertinoButton(
                        minimumSize: const Size.square(
                          CoveCupertinoTokens.controlSize,
                        ),
                        padding: EdgeInsets.zero,
                        color: CoveCupertinoColors.groupedSurface(context),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.floatingControlRadius,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: CoveCupertinoTokens.controlIconSize,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      CoveCupertinoTokens.pageHorizontalInset,
                      4,
                      CoveCupertinoTokens.pageHorizontalInset,
                      CoveCupertinoTokens.pageBottomInset,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CoveCupertinoFormField(
                          label: context.l10n.text('线路名称'),
                          controller: _name,
                          placeholder: context.l10n.text('输入线路名称'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? context.l10n.text('请输入线路名称')
                              : null,
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('服务器地址'),
                          controller: _address,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          placeholder: 'emby.example.com',
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? context.l10n.text('请输入服务器地址')
                              : null,
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('端口'),
                          controller: _port,
                          keyboardType: TextInputType.number,
                          placeholder: _scheme == 'https' ? '443' : '80',
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return null;
                            }
                            final port = int.tryParse(value.trim());
                            return port == null || port < 1 || port > 65535
                                ? context.l10n.text('请输入有效端口')
                                : null;
                          },
                        ),
                        const SizedBox(
                          height: CoveCupertinoTokens.formFieldSpacing,
                        ),
                        CoveCupertinoFormField(
                          label: context.l10n.text('路径（可选）'),
                          controller: _path,
                          autocorrect: false,
                          placeholder: 'emby',
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.l10n.text('配置'),
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 7),
                        CoveCupertinoGroupedSurface(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: CoveCupertinoTokens.groupContentInset,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context.l10n.text('使用 HTTPS'),
                                    style: CoveCupertinoTypography.body(
                                      context,
                                    ),
                                  ),
                                ),
                                CoveCupertinoSwitch(
                                  value: _scheme == 'https',
                                  onChanged: changeScheme,
                                  label: context.l10n.text('使用 HTTPS'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        CupertinoButton(
                          color: CupertinoColors.label.resolveFrom(context),
                          onPressed: _submit,
                          child: Text(
                            context.l10n.text(editing ? '保存' : '添加'),
                            style: TextStyle(
                              color: CupertinoColors.systemBackground.resolveFrom(
                                context,
                              ),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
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
