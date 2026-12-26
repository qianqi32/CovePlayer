import '../../app/cove_cupertino_design.dart';

import 'package:flutter/cupertino.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import 'session_controller.dart';

class PrivateSpaceControls {
  PrivateSpaceControls(this.context, this.session);
  final BuildContext context;
  final SessionController session;
  Future<String?> _promptPin(bool setup) async {
    if (!context.mounted) return null;
    if (setup && session.lockEnabled) {
      final confirmed = await showCoveConfirmationDialog(
        context,
        title: '重新设置应用 PIN',
        message: '系统锁屏验证已不可用。设置并确认新 PIN 后，将改用应用 PIN 解锁隐藏空间。',
        confirmLabel: '设置新 PIN',
      );
      if (!confirmed || !context.mounted) return null;
    }
    String? initial;
    String? error;
    var value = "";
    var revision = 0;
    return showCoveAdaptiveSheet<String>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          void submit() {
            final pin = value;
            if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
              refresh(() => error = '请输入 4–6 位数字');
              return;
            }
            if (setup && initial == null) {
              refresh(() {
                initial = pin;
                error = null;
                value = '';
                revision++;
              });
              return;
            }
            if (setup && initial != pin) {
              refresh(() {
                initial = null;
                error = '两次输入不一致，请重新设置';
                value = '';
                revision++;
              });
              return;
            }
            Navigator.pop(ctx, pin);
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CoveModalHeader(
                    title: setup
                        ? (initial == null ? '设置应用 PIN' : '再次输入 PIN')
                        : '解锁隐藏空间',
                  ),
                  CoveCupertinoFormSection(
                    children: [
                      CoveCupertinoInsetFieldRow(
                        label: '应用 PIN',
                        child: CupertinoTextField(
                          decoration: null,
                          placeholderStyle:
                              CoveCupertinoInsetFieldRow.placeholderStyle(ctx),
                          enableIMEPersonalizedLearning: false,
                          autocorrect: false,
                          enableSuggestions: false,
                          key: ValueKey(revision),
                          onChanged: (v) => value = v,
                          obscureText: true,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          placeholder: '4–6 位数字',
                          onSubmitted: (_) => submit(),
                        ),
                      ),
                      CoveCupertinoFormAction('确认', onPressed: submit),
                    ],
                  ),
                  if (error != null) Text(error!),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<bool> verify({bool setup = false, bool immediate = false}) async {
    try {
      if (await session.authenticateSpace(
        _promptPin,
        setup: setup,
        immediate: immediate,
      )) {
        return true;
      }
    } on Object {
      if (!context.mounted) return false;
    }
    if (context.mounted) showCoveFeedback(context, '验证未通过，请重试或检查系统锁屏设置');
    return false;
  }

  Future<void> configure() async {
    final action = await showCoveChoiceDialog<int>(
      context,
      title: '隐藏空间锁定',
      value: session.lockEnabled ? (session.immediateLock ? 0 : 60) : -1,
      choices: const [
        CoveChoiceOption(value: -1, label: '关闭'),
        CoveChoiceOption(value: 0, label: '进入后台立即锁定'),
        CoveChoiceOption(value: 60, label: '进入后台 1 分钟后锁定'),
      ],
    );
    if (!context.mounted || action == null) return;
    if (session.lockEnabled) {
      if (!await verify()) return;
      if (action < 0) {
        await session.disableSpaceLock();
      } else {
        await session.setSpaceGrace(action);
      }
    } else if (action >= 0) {
      await verify(setup: true, immediate: action == 0);
    }
  }
}
