import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';

import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/windows_window_controls.dart';

/// Controls the native Windows frame while a player route is active.
///
/// The runner owns the saved placement, so leaving a player restores its prior
/// normal or maximized window instead of persisting fullscreen bounds.
abstract final class WindowsPlayerWindow {
  static Future<bool> setFullscreen(bool enabled) =>
      CoveWindowsWindowControls.setFullscreen(enabled);

  static Future<bool> setMode(WindowsPlayerWindowMode mode) =>
      CoveWindowsWindowControls.setPlayerWindowMode(mode);

  static Future<bool> setAlwaysOnTop(bool enabled) =>
      CoveWindowsWindowControls.setPlayerWindowAlwaysOnTop(enabled);

  static Future<bool> setDimSecondaryDisplays(bool enabled) =>
      CoveWindowsWindowControls.setDimSecondaryDisplays(enabled);

  static Future<bool> setTaskbarPlaybackState({
    required bool visible,
    required bool playing,
    required bool hasPrevious,
    required bool hasNext,
  }) => CoveWindowsWindowControls.setTaskbarPlaybackState(
    visible: visible,
    playing: playing,
    hasPrevious: hasPrevious,
    hasNext: hasNext,
  );
}

/// Native window controls embedded in the player's visible top overlay.
class WindowsPlayerChrome extends StatelessWidget {
  const WindowsPlayerChrome({
    super.key,
    required this.title,
    this.onFullscreen,
    this.leading,
    this.trailing = const [],
  });

  final String title;
  final VoidCallback? onFullscreen;
  final Widget? leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final titleText = title.trim().isEmpty
        ? text.text('CovePlayer')
        : title.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trailingMaxWidth = (constraints.maxWidth * .48)
              .clamp(180.0, 560.0)
              .toDouble();
          return Row(
            spacing: 10,
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
                  onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CoveDesktopGlassPill(
                      onMedia: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ?leading,
                          Flexible(
                            child: fluent.Tooltip(
                              message: titleText,
                              child: Text(
                                titleText,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (trailing.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: trailingMaxWidth),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: CoveDesktopGlassPill(
                      onMedia: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: trailing,
                      ),
                    ),
                  ),
                ),
              CoveDesktopWindowPill(onMedia: true, onFullscreen: onFullscreen),
            ],
          );
        },
      ),
    );
  }
}
