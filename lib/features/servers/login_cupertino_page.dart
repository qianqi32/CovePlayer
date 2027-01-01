part of 'login_page.dart';

extension _LoginCupertinoPage on _LoginPageState {
  Widget _buildCupertinoPage(BuildContext context) {
    final text = context.l10n;
    final currentServer = _editingServer ?? widget.initialServer;
    final productKey = _kind.name;
    final productLabel = _kind.label;
    final accent = CoveCupertinoColors.controlAccent(context);

    return CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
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
                    height: CoveCupertinoLayout.usesAndroidStyle(context)
                        ? CoveCupertinoTypography.navigationBarHeight(context)
                        : CoveCupertinoTokens.controlSize,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          text.text(_editing ? '编辑资源' : '添加资源'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.navigationTitle(
                            context,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _cupertinoCircleAction(
                            label: text.text('返回'),
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Icon(
                              CupertinoIcons.back,
                              size: CoveCupertinoTokens.controlIconSize,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _cupertinoCircleAction(
                                label: text.text('从剪贴板识别'),
                                onPressed: _busy ? null : _pasteFromClipboard,
                                child: const Icon(
                                  CupertinoIcons.doc_on_clipboard,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 8),
                              CupertinoButton(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                color: accent,
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .onPrimary,
                                borderRadius: BorderRadius.circular(999),
                                onPressed: _busy ? null : _submitCupertino,
                                child: _submitting
                                    ? const CupertinoActivityIndicator(
                                        radius: 9,
                                      )
                                    : Text(
                                        text.text('保存'),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        CoveCupertinoTokens.pageHorizontalInset,
                        10,
                        CoveCupertinoTokens.pageHorizontalInset,
                        CoveCupertinoTokens.pageBottomInset +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Column(
                              children: [
                                SizedBox.square(
                                  dimension: 52,
                                  child: Image.asset(
                                    'assets/images/servers/$productKey.png',
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  productLabel,
                                  style: CoveCupertinoTypography.sectionTitle(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (_kind == ServerKind.fnos) _fnosHint(),
                          CoveCupertinoGroupedSurface(
                            child: Column(
                              children: [
                                _insetTextField(
                                  context,
                                  label: text.text('名称'),
                                  controller: _displayNameController,
                                  placeholder:
                                      currentServer?.displayName ??
                                      '可选，如：家庭媒体库',
                                  maxLength: 48,
                                ),
                                _insetDivider(context),
                                _insetTextField(
                                  context,
                                  label: text.text('主机'),
                                  controller: _hostController,
                                  placeholder: 'emby.example.com',
                                  keyboardType: TextInputType.url,
                                  onChanged: _handleHostChanged,
                                  onSubmitted: (_) {
                                    _normalizeHostInput();
                                    _usernameFocus.requestFocus();
                                  },
                                ),
                                _insetDivider(context),
                                _insetTextField(
                                  context,
                                  label: text.text('路径'),
                                  controller: _pathController,
                                  placeholder: 'emby（可选）',
                                ),
                                _insetDivider(context),
                                _insetTextField(
                                  context,
                                  label: text.text('端口'),
                                  controller: _portController,
                                  placeholder: _kind == ServerKind.fnos
                                      ? '8005'
                                      : '${_defaultPortFor(_scheme)}',
                                  keyboardType: TextInputType.number,
                                ),
                                _insetDivider(context),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 3,
                                  ),
                                  child: _cupertinoEditToggle(
                                    label: text.text('使用 HTTPS'),
                                    value: _scheme == 'https',
                                    onChanged: (value) =>
                                        _setScheme(value ? 'https' : 'http'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          CoveCupertinoGroupedSurface(
                            child: Column(
                              children: [
                                _insetTextField(
                                  context,
                                  label: text.text('用户'),
                                  controller: _usernameController,
                                  placeholder: text.text('请输入用户名'),
                                ),
                                _insetDivider(context),
                                _insetTextField(
                                  context,
                                  label: text.text('密码'),
                                  controller: _passwordController,
                                  obscureText: !_passwordVisible,
                                  placeholder: _passwordController.text.isEmpty
                                      ? (_savedPasswordMask ?? text.text('可选'))
                                      : null,
                                  textInputAction: TextInputAction.done,
                                  onChanged: (_) {
                                    if (!_passwordEdited) {
                                      _updateForm(() => _passwordEdited = true);
                                    }
                                  },
                                  onSubmitted: (_) =>
                                      _busy ? null : _submitCupertino(),
                                  suffix: CupertinoButton(
                                    minimumSize: const Size.square(32),
                                    padding: EdgeInsets.zero,
                                    onPressed: _busy
                                        ? null
                                        : _togglePasswordVisibility,
                                    child: Icon(
                                      _passwordVisible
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
                          const SizedBox(height: 16),
                          CoveCupertinoGroupedSurface(
                            child: Column(
                              children: [
                                if (_kind == ServerKind.emby) ...[
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    onPressed: _busy ? null : _openRoutes,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            text.text('线路管理'),
                                            style: CoveCupertinoTypography.body(
                                              context,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _editing
                                              ? (currentServer?.routeName ??
                                                    '主线路')
                                              : _draftManualRoutes.isEmpty
                                              ? text.text('主线路')
                                              : '${1 + _draftManualRoutes.length} ${text.text('条线路')}',
                                          style:
                                              CoveCupertinoTypography.settingsValue(
                                                context,
                                              ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          CupertinoIcons.chevron_forward,
                                          size: 16,
                                          color: CupertinoColors.tertiaryLabel
                                              .resolveFrom(context),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _insetDivider(context),
                                ],
                                CupertinoButton(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  onPressed: () => _updateForm(
                                    () => _advancedSettingsExpanded =
                                        !_advancedSettingsExpanded,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          text.text('高级设置'),
                                          style: CoveCupertinoTypography.body(
                                            context,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        _advancedSettingsExpanded
                                            ? CupertinoIcons.chevron_down
                                            : CupertinoIcons.chevron_forward,
                                        size: 16,
                                        color: CupertinoColors.tertiaryLabel
                                            .resolveFrom(context),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_advancedSettingsExpanded) ...[
                                  _insetDivider(context),
                                  _insetTextField(
                                    context,
                                    label: text.text('备注'),
                                    controller: _noteController,
                                    placeholder: text.text('输入备注信息（可选）'),
                                    maxLength: 24,
                                    textInputAction: TextInputAction.done,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_showQuickConnect) _quickConnectButton(),
                          CupertinoButton(
                            color: CupertinoColors
                                .secondarySystemGroupedBackground
                                .resolveFrom(context),
                            borderRadius: BorderRadius.circular(14),
                            onPressed: _busy ? null : _testConnection,
                            child: _testingConnection
                                ? const CupertinoActivityIndicator(radius: 9)
                                : Text(
                                    text.text('测试连接'),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: accent,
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
      ),
    );
  }
}
