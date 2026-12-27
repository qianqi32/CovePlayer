import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../home/forward_widgets.dart';
import 'forward_widget_metadata.dart';

bool homeModule(Map m) => {'media_list', 'category'}.contains(m['type']);

class ForwardParameterInput extends StatelessWidget {
  const ForwardParameterInput(
    this.field,
    this.controller,
    this.changed, {
    super.key,
  });
  final ForwardMap field;
  final TextEditingController controller;
  final ValueChanged<String> changed;
  @override
  Widget build(BuildContext context) {
    final hints = field['placeholders'];
    final options = field['enumOptions'];
    final choices = [
      if (options is List) ...options,
      if (hints is List) ...hints,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CoveCupertinoInputRow(
          label: field['label'],
          controller: controller,
          enabled: true,
          placeholder:
              field['defaultValue']?.toString() ??
              field['description']?.toString(),
          onChanged: changed,
        ),
        if (choices.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final o in choices)
                  CupertinoButton(
                    onPressed: () {
                      controller.text = o is Map ? '${o['value']}' : '$o';
                      changed(controller.text);
                    },
                    child: Text(
                      o is Map
                          ? '${o['title'] ?? o['label'] ?? o['value']}'
                          : '$o',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class ForwardGlobals extends StatefulWidget {
  const ForwardGlobals(this.entry, {super.key});
  final ForwardMap entry;
  @override
  State<ForwardGlobals> createState() => _GlobalsState();
}

class _GlobalsState extends State<ForwardGlobals> {
  late final fields = objects(widget.entry['meta']['globalParams']);
  late final values = mergeWidgetParams(
    widget.entry['meta'],
    {},
    {},
    widget.entry['globals'] ?? {},
  );
  late final controllers = {
    for (final p in fields)
      p['name']: TextEditingController(
        text: '${widget.entry['globals']?[p['name']] ?? ''}',
      ),
  };
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    try {
      await ForwardWidgets.instance.saveGlobals(widget.entry['meta']['id'], {
        for (final p in fields)
          if (visibleParameter(p, values) &&
              p['type'] != 'constant' &&
              controllers[p['name']]!.text.trim().isNotEmpty)
            p['name']: controllers[p['name']]!.text,
      });
      if (mounted) showCoveFeedback(context, '已保存全局参数');
    } catch (_) {
      if (mounted) showCoveFeedback(context, '保存全局参数失败');
    }
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoFormSection(
    title: '全局参数',
    children: [
      for (final p in fields)
        if (visibleParameter(p, values) && p['type'] != 'constant')
          ForwardParameterInput(
            p,
            controllers[p['name']]!,
            (v) => setState(
              () =>
                  values[p['name']] = v.trim().isEmpty ? p['defaultValue'] : v,
            ),
          ),
      CoveCupertinoFormAction('保存全局参数', onPressed: save),
    ],
  );
}
