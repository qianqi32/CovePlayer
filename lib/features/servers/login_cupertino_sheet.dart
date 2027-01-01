part of 'login_page.dart';

extension _LoginCupertinoSheet on _LoginPageState {
  Widget _buildCupertinoSheet(BuildContext context, String title) {
    final text = context.l10n;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - bottomInset;
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryBackground = CupertinoColors.systemGroupedBackground
        .resolveFrom(context);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: Container(
          constraints: BoxConstraints(maxHeight: availableHeight * .92),
          decoration: BoxDecoration(
            color: secondaryBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 5,
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemGrey3.resolveFrom(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: labelColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _editing
                                  ? '修改${_kind.label}连接与资源信息'
                                  : '连接${_kind.label}媒体服务器',
                              style: TextStyle(
                                fontSize: 14,
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        minimumSize: const Size.square(42),
                        padding: EdgeInsets.zero,
                        color: CupertinoColors.secondarySystemGroupedBackground
                            .resolveFrom(context),
                        borderRadius: BorderRadius.circular(21),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: 18,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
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
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_kind == ServerKind.fnos) _fnosHint(),
                          _cupertinoField(
                            label: text.text('服务器地址'),
                            controller: _hostController,
                            placeholder: 'emby.example.com',
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            onChanged: _handleHostChanged,
                            onSubmitted: (_) {
                              _normalizeHostInput();
                              _usernameFocus.requestFocus();
                            },
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return text.text('请输入服务器地址');
                              }
                              return _parseHostInput(value) == null
                                  ? text.text('请输入有效的服务器地址')
                                  : null;
                            },
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 4,
                                        bottom: 7,
                                      ),
                                      child: Text(
                                        text.text('协议'),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: CupertinoColors.secondaryLabel
                                              .resolveFrom(context),
                                        ),
                                      ),
                                    ),
                                    CoveSegmentedControl<String>(
                                      value: _scheme,
                                      items: const [
                                        CoveSegmentedItem(
                                          value: 'https',
                                          label: 'HTTPS',
                                        ),
                                        CoveSegmentedItem(
                                          value: 'http',
                                          label: 'HTTP',
                                        ),
                                      ],
                                      onChanged: _busy ? null : _setScheme,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _cupertinoField(
                                  label: text.text('端口'),
                                  controller: _portController,
                                  placeholder: _kind == ServerKind.fnos
                                      ? '8005'
                                      : '${_defaultPortFor(_scheme)}',
                                  keyboardType: TextInputType.number,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return null;
                                    }
                                    final port = int.tryParse(value.trim());
                                    return port == null ||
                                            port < 1 ||
                                            port > 65535
                                        ? text.text('请输入有效端口')
                                        : null;
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('路径（可选）'),
                            controller: _pathController,
                            placeholder: 'emby',
                            autocorrect: false,
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('显示名称（可选）'),
                            controller: _displayNameController,
                            autocorrect: false,
                            maxLength: 48,
                          ),
                          if (_editing) ...[
                            const SizedBox(height: 14),
                            _cupertinoField(
                              label: text.text('备注（可选）'),
                              controller: _noteController,
                              maxLength: 24,
                            ),
                            if (_kind == ServerKind.emby) ...[
                              const SizedBox(height: 14),
                              _cupertinoRouteManagement(context),
                            ],
                          ],
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('用户名'),
                            controller: _usernameController,
                            autocorrect: false,
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? text.text('请输入用户名')
                                : null,
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('密码'),
                            controller: _passwordController,
                            obscureText: !_passwordVisible,
                            enableSuggestions: false,
                            autocorrect: false,
                            placeholder: _passwordController.text.isEmpty
                                ? _savedPasswordMask
                                : null,
                            suffix: CupertinoButton(
                              minimumSize: const Size.square(36),
                              padding: EdgeInsets.zero,
                              onPressed: _busy
                                  ? null
                                  : _togglePasswordVisibility,
                              child: Icon(
                                _passwordVisible
                                    ? CupertinoIcons.eye_slash
                                    : CupertinoIcons.eye,
                                size: 20,
                              ),
                            ),
                            onChanged: (_) {
                              if (!_passwordEdited) {
                                _updateForm(() => _passwordEdited = true);
                              }
                            },
                            onSubmitted: (_) => _busy ? null : _submit(),
                          ),
                          if (_showQuickConnect) _quickConnectButton(),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: CoveButton(
                          tone: CoveButtonTone.outlined,
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: Text(text.text('取消')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CoveButton(
                          tone: CoveButtonTone.filled,
                          onPressed: _busy ? null : _submit,
                          child: _submitting
                              ? CupertinoActivityIndicator(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                )
                              : Text(text.text(_editing ? '保存' : '连接')),
                        ),
                      ),
                    ],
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
