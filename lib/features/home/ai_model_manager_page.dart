import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/ai/ai_model_manager.dart';
import '../../app/cove_feedback.dart';

class AiModelManagerPage extends StatefulWidget {
  const AiModelManagerPage({super.key});
  @override
  State<AiModelManagerPage> createState() => _AiModelManagerPageState();
}

class _AiModelManagerPageState extends State<AiModelManagerPage> {
  final manager = AiModelManager.shared;
  final states = <String, bool>{};
  Future<void> _import(AiModelSpec spec) async {
    final file = await openFile();
    if (file == null) return;
    try {
      await manager.importFile(spec, file);
      if (mounted) setState(() => states[spec.id] = true);
    } on Object catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error.toString(),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI 模型管理中心')),
    body: ListView(
      children: [
        const ListTile(title: Text('模型仅在你主动导入后保存在本机，不会打进安装包。')),
        for (final spec in AiModelManager.catalog)
          FutureBuilder<bool>(
            future: manager.exists(spec),
            builder: (context, snapshot) => ListTile(
              title: Text(spec.label),
              subtitle: Text(
                snapshot.data == true || states[spec.id] == true
                    ? '已安装'
                    : '未安装',
              ),
              trailing: Wrap(
                children: [
                  TextButton(
                    onPressed: () => _import(spec),
                    child: const Text('导入'),
                  ),
                  if (snapshot.data == true)
                    TextButton(
                      onPressed: () async {
                        await manager.delete(spec);
                        if (mounted) setState(() {});
                      },
                      child: const Text('删除'),
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
