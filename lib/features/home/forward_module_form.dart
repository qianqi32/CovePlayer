part of 'forward_widget_pages.dart';

class _ModuleForm extends StatefulWidget {
  const _ModuleForm({
    required this.globals,
    required this.meta,
    required this.module,
    required this.initial,
    required this.preset,
    required this.picker,
  });
  final WidgetJson globals;
  final ForwardModulePicker picker;
  final WidgetJson preset;
  final WidgetJson meta;
  final WidgetJson module;
  final CupertinoHomeDataSourceConfiguration initial;

  @override
  State<_ModuleForm> createState() => _ModuleFormState();
}

class _ModuleFormState extends State<_ModuleForm> {
  late final fields = <String, WidgetJson>{
    for (final field in [
      ...?widget.meta['globalParams'] as List?,
      ...?widget.module['params'] as List?,
    ].whereType<WidgetJson>())
      if (field['name'] is String &&
          !{'page', 'offset', 'count'}.contains(field['type']))
        field['name']: field,
  };
  late final same =
      widget.initial.widgetId == widget.meta['id'] &&
      widget.initial.functionName == widget.module['functionName'] &&
      widget.initial.filterName ==
          (widget.module['title'] ?? widget.module['functionName']);
  late final values = <String, dynamic>{
    for (final pair in fields.entries)
      pair.key: pair.value['defaultValue'] ?? pair.value['value'] ?? '',
    if (same)
      for (final key in fields.keys)
        if (widget.initial.parameters.containsKey(key) &&
            fields[key]!['type'] != 'constant')
          key: widget.initial.parameters[key],
    ...widget.preset,
    ...widget.globals,
  };
  late String page = same ? '${widget.initial.page}' : '1';
  late String count = same ? '${widget.initial.itemCount}' : '20';
  final _controllers = <String, TextEditingController>{};
  late final _pageController = TextEditingController(text: page);
  late final _countController = TextEditingController(text: count);

  TextEditingController _controllerFor(String key) => _controllers.putIfAbsent(
    key,
    () => TextEditingController(text: '${values[key]}'),
  );

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _pageController.dispose();
    _countController.dispose();
    super.dispose();
  }

  CupertinoHomeDataSourceConfiguration? _configuration() {
    final start = int.tryParse(page);
    final size = int.tryParse(count);
    if (start == null ||
        start < 1 ||
        start > 500 ||
        size == null ||
        size < 1 ||
        size > 40) {
      showCoveFeedback(context, '页码范围为 1–500，每页显示 1–40 项');
      return null;
    }
    for (final pair in fields.entries) {
      if (visibleParameter(pair.value, values) &&
          pair.value['required'] == true &&
          '${values[pair.key]}'.trim().isEmpty) {
        showCoveFeedback(context, '请填写${pair.value['title'] ?? pair.key}');
        return null;
      }
    }
    return CupertinoHomeDataSourceConfiguration(
      provider: CupertinoHomeDataProvider.script,
      widgetId: widget.meta['id'],
      functionName: widget.module['functionName'],
      filterName: widget.module['title'] ?? widget.module['functionName'],
      parameters: {
        for (final entry in values.entries)
          if (!widget.globals.containsKey(entry.key)) entry.key: entry.value,
        if ((widget.module['params'] as List? ?? []).any(
          (field) => {'page', 'offset'}.contains(field['type']),
        ))
          '__covePaging': true,
      },
      page: start,
      itemCount: size,
    );
  }

  CupertinoHomeContentSnapshot? _result;
  bool _showLog = false;
  String _log = '';
  int _revision = 0;

  void _edit(VoidCallback update) {
    setState(() {
      update();
      _revision++;
      _result = null;
    });
  }

  Future<void> _preview() async {
    final source = _configuration();
    if (source == null || _result?.isWaiting == true) return;
    final revision = _revision;
    FocusScope.of(context).unfocus();
    setState(() {
      _showLog = false;
      _log = '';
      _result = CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.waiting,
      );
    });
    final client = TmdbClient(
      token: widget.picker.tmdbToken,
      preferences: widget.picker.preferences,
    );
    final store = ForwardWidgets.instance;
    try {
      final rows = await store.load(source, client, force: true);
      if (!mounted || revision != _revision) return;
      setState(
        () => _result = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          tmdbItems: rows,
        ),
      );
    } catch (error) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _showLog = true;
        _result = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          error: error,
        );
      });
    } finally {
      if (mounted && revision == _revision) {
        _log = store.logs(source.widgetId!).firstOrNull ?? '暂无运行记录';
      }
      client.dispose();
    }
  }

  Widget _field(String key, WidgetJson field) {
    final options = (field['enumOptions'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final title = '${field['title'] ?? key}';
    if (options.isEmpty) {
      return ForwardParameterInput(
        field,
        _controllerFor(key),
        (value) => _edit(() => values[key] = value),
      );
    }
    if (options.length <= 5) {
      final accent = CoveCupertinoColors.selectionAccent(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: CoveCupertinoTypography.settingsTitle(context)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in options) ...[
                  Builder(
                    builder: (context) {
                      final selected = '${values[key]}' == '${option['value']}';
                      return CupertinoButton(
                        minimumSize: const Size(0, 32),
                        borderRadius: BorderRadius.circular(16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        color: selected
                            ? accent.withValues(alpha: .14)
                            : CupertinoColors.tertiarySystemFill.resolveFrom(
                                context,
                              ),
                        onPressed: () =>
                            _edit(() => values[key] = option['value']),
                        child: Text(
                          '${option['title'] ?? option['value']}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? accent
                                : CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    }
    final selected = options
        .where((option) => '${option['value']}' == '${values[key]}')
        .firstOrNull;
    return CupertinoListTile(
      title: Text(title),
      additionalInfo: Text('${selected?['title'] ?? '请选择'}'),
      trailing: const CupertinoListTileChevron(),
      onTap: () async {
        final choice = await showCoveActionSheet<Map>(
          context: context,
          builder: (sheet) => CoveActionSheet(
            title: Text(title),
            actions: [
              for (final option in options)
                CoveSheetAction(
                  onPressed: () => Navigator.pop(sheet, option),
                  child: Text('${option['title'] ?? option['value']}'),
                ),
            ],
            cancelButton: CoveSheetAction(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('取消'),
            ),
          ),
        );
        if (mounted && choice != null) {
          _edit(() => values[key] = choice['value']);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '${widget.module['title'] ?? widget.module['functionName']}',
    role: CoveCupertinoPageRole.standard,
    trailing: CoveCupertinoGlassIconButton(
      icon: CupertinoIcons.play_fill,
      label: '测试运行',
      onPressed: _result?.isWaiting == true ? null : _preview,
    ),
    children: [
      if (widget.module['description'] != null) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          child: Text(
            '${widget.module['description']}',
            style: CoveCupertinoTypography.settingsDescription(context),
          ),
        ),
      ],
      if (fields.values.any((field) => field['type'] != 'constant')) ...[
        CoveCupertinoFormSection(
          title: '参数',
          children: [
            for (final pair in fields.entries)
              if (!widget.globals.containsKey(pair.key) &&
                  pair.value['type'] != 'constant' &&
                  visibleParameter(pair.value, values))
                _field(pair.key, pair.value),
          ],
        ),
        const SizedBox(height: 18),
      ],
      CoveCupertinoFormSection(
        title: '分页',
        children: [
          if ((widget.module['params'] as List? ?? []).any(
            (field) => {'page', 'offset'}.contains(field['type']),
          ))
            CoveCupertinoInputRow(
              label: '起始页',
              controller: _pageController,
              enabled: true,
              keyboardType: TextInputType.number,
              onChanged: (value) => _edit(() => page = value),
            ),
          CoveCupertinoInputRow(
            label: '显示数量',
            controller: _countController,
            enabled: true,
            keyboardType: TextInputType.number,
            onChanged: (value) => _edit(() => count = value),
          ),
        ],
      ),
      if (widget.picker.entry == null) ...[
        const SizedBox(height: 18),
        CoveCupertinoFormSection(
          children: [
            CoveCupertinoFormAction(
              '使用此数据源',
              onPressed: () {
                final source = _configuration();
                if (source != null) Navigator.pop(context, source);
              },
            ),
          ],
        ),
      ],
      if (_result case final result?) ...[
        const SizedBox(height: 18),
        prism.SegmentedControl<bool>(
          value: _showLog,
          segments: const [(false, '结果预览'), (true, '日志')],
          onChanged: (value) => setState(() => _showLog = value),
        ),
        const SizedBox(height: 12),
        CoveCupertinoFormSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: result.isWaiting
                  ? const Center(child: CupertinoActivityIndicator())
                  : _showLog
                  ? Text(
                      _log,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'monospace',
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    )
                  : CupertinoHomeComponentPreview(
                      component: _posterComponent(result.source),
                      preferences: widget.picker.preferences,
                      snapshot: result,
                    ),
            ),
          ],
        ),
      ],
    ],
  );
}
