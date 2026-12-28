import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter/material.dart'
    show ReorderableDragStartListener, ReorderableListView;

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import '../library/tmdb_api.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import 'cupertino_home_components.dart';
import 'forward_widget_pages.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'cupertino_home_page_management.dart';
import 'cupertino_library_controller.dart';
import 'recommended_home.dart';
part 'home_editor_content.dart';
part 'home_component_editor.dart';

part 'home_component_options.dart';
part 'home_editor_sources.dart';
part 'home_editor_filters.dart';

class CupertinoHomePageEditor extends StatefulWidget {
  const CupertinoHomePageEditor({
    super.key,
    required this.initialPage,
    required this.data,
    required this.preferences,
    required this.servers,
    required this.tmdbToken,
    required this.onSave,
    this.sourceServer,
    this.initializeSourceLibraries = false,
    this.onDelete,
    this.onReset,
  });

  final CupertinoHomePageConfiguration initialPage;
  final CupertinoLibraryController data;
  final AppPreferences preferences;
  final List<Server> servers;
  final String tmdbToken;
  final Server? sourceServer;
  final bool initializeSourceLibraries;
  final Future<void> Function(CupertinoHomePageConfiguration) onSave;
  final Future<void> Function()? onDelete;
  final Future<void> Function()? onReset;

  @override
  State<CupertinoHomePageEditor> createState() =>
      _CupertinoHomePageEditorState();
}

class _CupertinoHomePageEditorState extends State<CupertinoHomePageEditor> {
  void _refreshView(VoidCallback change) => setState(change);

  late final _name = TextEditingController(text: widget.initialPage.name);
  late var _icon = widget.initialPage.icon;
  late String? _iconArtwork = widget.initialPage.iconArtwork;
  late String? _iconImage = widget.initialPage.iconImage;
  late var _carouselEnabled = widget.initialPage.carouselEnabled;
  late var _carouselSource = widget.initialPage.carouselSource;
  late final _components = List<CupertinoHomeComponentConfiguration>.of(
    widget.initialPage.components,
  );
  var _saving = false;
  var _confirmingExit = false;
  var _expandedLibraries = false;
  late final CupertinoHomeContentController _content;
  late CupertinoHomePageConfiguration _initialDraft;
  late final List<CupertinoHomeComponentConfiguration> _initialComponents;
  final _componentMenuKeys = <String, GlobalKey>{};

  bool get _identityLocked => widget.sourceServer != null;

  CupertinoHomePageConfiguration get _draftPage => widget.initialPage.copyWith(
    name: _identityLocked
        ? widget.sourceServer!.displayName
        : _name.text.trim().isEmpty
        ? widget.initialPage.name
        : _name.text.trim(),
    icon: _identityLocked ? CupertinoHomePageIcon.rectangleStack : _icon,
    iconArtwork: _iconArtwork,
    clearIconArtwork: _iconArtwork == null,
    iconImage: _iconImage,
    clearIconImage: _iconImage == null,
    carouselEnabled: _carouselEnabled,
    carouselSource: _carouselSource,
    components: _components,
  );

  bool get _hasChanges {
    final current = _draftPage.copyWith(
      name: _identityLocked
          ? widget.sourceServer!.displayName
          : _name.text.trim(),
    );
    final initial = _initialDraft.copyWith(components: _initialComponents);
    return jsonEncode(current.toJson()) != jsonEncode(initial.toJson());
  }

  CupertinoHomePageConfiguration get _previewPage {
    final page = _draftPage;
    if (!widget.initializeSourceLibraries ||
        page.components.any(
          (component) =>
              component.dataSource.provider ==
                  CupertinoHomeDataProvider.server &&
              !component.view.isCategory &&
              component.dataSource.serverSource ==
                  CupertinoHomeComponentSource.libraries &&
              component.dataSource.filterId == null,
        )) {
      return page;
    }
    return page.copyWith(
      components: [
        ...page.components,
        CupertinoHomeComponentConfiguration(
          id: '__library_discovery__',
          source: CupertinoHomeComponentSource.libraries,
          view: CupertinoHomeComponentView.libraries,
          dataSource: CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.libraries,
            serverId: widget.sourceServer?.id,
          ),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _initialDraft = _draftPage;
    _initialComponents = List.of(_components);
    _content = CupertinoHomeContentController(
      cache: widget.data.homeCache,
      seed: widget.data.initialItems,
      session: widget.data.session,
      tmdbToken: widget.tmdbToken,
      preferences: widget.preferences,
      page: _previewPage,
      defaultServerId: widget.sourceServer?.id,
    );
    _content.addListener(_expandLibraryComponents);
    _expandLibraryComponents();
  }

  @override
  void dispose() {
    _content.removeListener(_expandLibraryComponents);
    _content.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    if (_confirmingExit || _saving) return;
    _confirmingExit = true;
    try {
      final action = await showCoveDialog<_EditorExitAction>(
        context,
        builder: (dialogContext) => CoveCupertinoAlert(
          title: const Text('保存修改？'),
          content: const Text('离开前可以保存或放弃当前修改。'),
          actions: [
            CoveCupertinoAlertAction(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('继续编辑'),
            ),
            CoveCupertinoAlertAction(
              destructive: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.discard),
              child: const Text('放弃修改'),
            ),
            CoveCupertinoAlertAction(
              primary: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.save),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      switch (action) {
        case _EditorExitAction.save:
          await _save();
        case _EditorExitAction.discard:
          Navigator.pop(context);
        case null:
          break;
      }
    } finally {
      _confirmingExit = false;
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _identityLocked
        ? widget.sourceServer!.displayName
        : _name.text.trim();
    if (name.isEmpty) {
      showCoveFeedback(
        context,
        '请输入页面名称',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.initialPage.copyWith(
          name: name,
          icon: _identityLocked ? CupertinoHomePageIcon.rectangleStack : _icon,
          iconArtwork: _iconArtwork,
          clearIconArtwork: _iconArtwork == null,
          iconImage: _iconImage,
          clearIconImage: _iconImage == null,
          carouselEnabled: _carouselEnabled,
          carouselSource: _carouselSource,
          components: _components,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '页面保存失败，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final reset = widget.onReset != null;
    final onDelete = widget.onReset ?? widget.onDelete;
    if (onDelete == null || _saving) return;
    setState(() => _saving = true);
    try {
      final deleted = await showCoveConfirmationDialog(
        context,
        title: reset ? '恢复默认布局？' : '删除“${widget.initialPage.name}”？',
        message: reset ? '此服务器的自定义布局将被移除。' : '页面配置会被移除，媒体内容不会受到影响。',
        confirmLabel: reset ? '恢复默认布局' : '删除',
        destructive: true,
        onConfirm: onDelete,
        failureMessage: reset ? '恢复失败，请重试' : '页面删除失败，请重试',
      );
      if (deleted && mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectIcon() async {
    final selected = await showCoveAdaptiveSheet<_PageIconSelection>(
      context,
      builder: (_) => _CupertinoHomePageIconPicker(
        icon: _icon,
        artwork: _iconArtwork,
        image: _iconImage,
      ),
      snapBuilder: (_, controller) => _CupertinoHomePageIconPicker(
        icon: _icon,
        artwork: _iconArtwork,
        image: _iconImage,
        scrollController: controller,
      ),
    );
    if (mounted && selected != null) {
      setState(() {
        _icon = selected.icon;
        _iconArtwork = selected.artwork;
        _iconImage = selected.image;
      });
    }
  }

  Future<void> _editCarouselSource() async {
    final result =
        await showCoveAdaptiveSheet<CupertinoHomeDataSourceConfiguration>(
          context,
          longList: true,
          builder: (_) => _CupertinoCarouselSourceSheet(
            initial: _carouselSource,
            tmdbToken: widget.tmdbToken,
            preferences: widget.preferences,
            servers: widget.servers,
            data: widget.data,
            lockedServerId: widget.sourceServer?.id,
          ),
        );
    if (mounted && result != null) {
      setState(() => _carouselSource = result);
      _syncPreview();
    }
  }

  Future<void> _addComponent() async {
    final source = CupertinoHomeDataSourceConfiguration.server(
      CupertinoHomeComponentSource.latest,
      serverId: widget.sourceServer?.id ?? widget.servers.firstOrNull?.id,
    );
    final component = CupertinoHomeComponentConfiguration(
      id: 'component_${DateTime.now().microsecondsSinceEpoch}',
      source: source.serverSource,
      view: CupertinoHomeComponentConfiguration.defaultView(source),
      dataSource: source,
      showRating: false,
    );
    final result = await _openComponentEditor(component, isNew: true);
    if (mounted && result != null) {
      setState(() => _components.add(result));
      _syncPreview();
    }
  }

  Future<CupertinoHomeComponentConfiguration?> _openComponentEditor(
    CupertinoHomeComponentConfiguration component, {
    bool isNew = false,
  }) => showCoveAdaptiveSheet<CupertinoHomeComponentConfiguration>(
    context,
    barrierDismissible: false,
    longList: true,
    builder: (_) => _CupertinoHomeComponentEditor(
      data: widget.data,
      initial: component,
      preferences: widget.preferences,
      servers: widget.servers,
      lockedServerId: widget.sourceServer?.id,
      session: widget.data.session,
      tmdbToken: widget.tmdbToken,
      isNew: isNew,
    ),
  );

  Future<void> _editComponent(int index) async {
    final result = await _openComponentEditor(_components[index]);
    if (!mounted || result == null) return;
    setState(() => _components[index] = result);
    _syncPreview();
  }

  Future<void> _showComponentActions(int index) async {
    final component = _components[index];
    final anchorContext = _componentMenuKeys[component.id]?.currentContext;
    if (anchorContext == null) return;
    final action = await showCoveCupertinoAnchoredMenu<_ComponentCardAction>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭组件选项',
      items: [
        const CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.edit,
          icon: CupertinoIcons.pencil,
          label: '编辑',
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.toggleHidden,
          icon: component.hidden
              ? CupertinoIcons.eye
              : CupertinoIcons.eye_slash,
          label: component.hidden ? '显示' : '隐藏',
        ),
        const CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.delete,
          icon: CupertinoIcons.trash,
          label: '删除',
          destructive: true,
          separatorBefore: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _ComponentCardAction.edit:
        await _editComponent(index);
      case _ComponentCardAction.toggleHidden:
        setState(() {
          _components[index] = component.copyWith(hidden: !component.hidden);
        });
        _syncPreview();
      case _ComponentCardAction.delete:
        final confirmed = await _confirmComponentDeletion();
        if (!mounted || !confirmed) return;
        setState(() => _components.removeAt(index));
        _syncPreview();
    }
  }

  Future<bool> _confirmComponentDeletion() => showCoveConfirmationDialog(
    context,
    title: '删除这个组件？',
    message: '组件配置会从当前页面移除。',
    confirmLabel: '删除',
    destructive: true,
  );

  void _syncPreview() => _content.update(
    page: _previewPage,
    defaultServerId: widget.sourceServer?.id,
  );

  void _expandLibraryComponents() {
    if (!widget.initializeSourceLibraries || _expandedLibraries || !mounted) {
      return;
    }
    final discovery = _previewPage.components
        .where(
          (component) =>
              component.dataSource.provider ==
                  CupertinoHomeDataProvider.server &&
              !component.view.isCategory &&
              component.dataSource.serverSource ==
                  CupertinoHomeComponentSource.libraries &&
              component.dataSource.filterId == null,
        )
        .firstOrNull;
    if (discovery == null) return;
    final snapshot = _content.snapshots[discovery.id];
    if (snapshot == null || snapshot.isWaiting || snapshot.error != null) {
      return;
    }
    _expandedLibraries = true;
    final configuredIds = _components
        .map((component) => component.dataSource.filterId)
        .whereType<String>()
        .toSet();
    final additions = snapshot.mediaItems
        .where((library) => !configuredIds.contains(library.id))
        .map(
          (library) => CupertinoHomeComponentConfiguration(
            id: _libraryComponentId(library.id),
            source: CupertinoHomeComponentSource.latest,
            view: CupertinoHomeComponentView.poster,
            title: library.name,
            showRating: false,
            dataSource: CupertinoHomeDataSourceConfiguration.server(
              CupertinoHomeComponentSource.latest,
              serverId: widget.sourceServer?.id,
              filterId: library.id,
              filterName: library.name,
            ),
          ),
        )
        .toList();
    if (additions.isEmpty) return;
    final recentIndex = _components.indexWhere(
      (component) =>
          component.dataSource.provider == CupertinoHomeDataProvider.server &&
          component.dataSource.serverSource ==
              CupertinoHomeComponentSource.latest &&
          component.dataSource.filterId == null,
    );
    final initialRecentIndex = _initialComponents.indexWhere(
      (component) =>
          component.dataSource.provider == CupertinoHomeDataProvider.server &&
          component.dataSource.serverSource ==
              CupertinoHomeComponentSource.latest &&
          component.dataSource.filterId == null,
    );
    setState(() {
      _initialComponents.insertAll(
        initialRecentIndex < 0 ? _initialComponents.length : initialRecentIndex,
        additions,
      );
      _components.insertAll(
        recentIndex < 0 ? _components.length : recentIndex,
        additions,
      );
    });
    _syncPreview();
  }

  String _libraryComponentId(String libraryId) {
    final value = 'library_$libraryId';
    return value.length <= 64 ? value : value.substring(0, 64);
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(
      () => _components.insert(newIndex, _components.removeAt(oldIndex)),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        !_saving &&
        (!CoveCupertinoLayout.usesAndroidStyle(context) || !_hasChanges),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop &&
          !_saving &&
          CoveCupertinoLayout.usesAndroidStyle(context) &&
          _hasChanges) {
        _confirmExit();
      }
    },
    child: CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _navigation(context),
            Expanded(
              child: IgnorePointer(
                ignoring: _saving,
                child: ExcludeFocus(
                  excluding: _saving,
                  child: _editorContent(context),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

typedef _PageIconSelection = ({
  CupertinoHomePageIcon icon,
  String? artwork,
  String? image,
});

class _CupertinoHomePageIconPicker extends StatefulWidget {
  const _CupertinoHomePageIconPicker({
    required this.icon,
    this.artwork,
    this.image,
    this.scrollController,
  });

  final CupertinoHomePageIcon icon;
  final String? artwork;
  final String? image;
  final ScrollController? scrollController;

  @override
  State<_CupertinoHomePageIconPicker> createState() =>
      _CupertinoHomePageIconPickerState();
}

class _CupertinoHomePageIconPickerState
    extends State<_CupertinoHomePageIconPicker> {
  bool _importing = false;

  Future<void> _importImage() async {
    if (_importing) return;
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '图片', extensions: ['png', 'jpg', 'jpeg', 'webp']),
        ],
      );
      if (selected == null || !mounted) return;
      setState(() => _importing = true);
      final bytes = await selected.readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) {
        throw const FormatException('图片不能超过 8 MB');
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final side = frame.image.width < frame.image.height
              ? frame.image.width.toDouble()
              : frame.image.height.toDouble();
          final recorder = ui.PictureRecorder();
          ui.Canvas(recorder).drawImageRect(
            frame.image,
            ui.Rect.fromLTWH(
              (frame.image.width - side) / 2,
              (frame.image.height - side) / 2,
              side,
              side,
            ),
            const ui.Rect.fromLTWH(0, 0, 80, 80),
            ui.Paint()..filterQuality = ui.FilterQuality.high,
          );
          final picture = recorder.endRecording();
          try {
            final cropped = await picture.toImage(80, 80);
            try {
              final png = await cropped.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png == null || png.lengthInBytes > 36 * 1024) {
                throw const FormatException('图片处理失败，请选择其他图片');
              }
              if (mounted) {
                Navigator.pop<_PageIconSelection>(context, (
                  icon: widget.icon,
                  artwork: null,
                  image: base64Encode(png.buffer.asUint8List()),
                ));
              }
            } finally {
              cropped.dispose();
            }
          } finally {
            picture.dispose();
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } on Object catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error is FormatException ? error.message : '无法读取图片，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final artworks = [
      for (var index = 1; index <= 20; index++)
        'portrait_${index.toString().padLeft(2, '0')}',
    ];
    Widget buildArtwork(BuildContext context, int index) {
      final isUpload = index == artworks.length;
      final artwork = isUpload ? null : artworks[index];
      final selected = isUpload
          ? widget.image != null
          : widget.image == null && widget.artwork == artwork;
      return Semantics(
        label: isUpload ? '从设备选择图片' : '插画头像 ${index + 1}',
        selected: selected,
        button: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          onPressed: _importing
              ? null
              : isUpload
              ? _importImage
              : () => Navigator.pop<_PageIconSelection>(context, (
                  icon: widget.icon,
                  artwork: artwork,
                  image: null,
                )),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              border: selected
                  ? Border.all(
                      color: CoveCupertinoColors.controlAccent(context),
                      width: 2.5,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: isUpload
                ? widget.image == null
                      ? _importing
                            ? const CupertinoActivityIndicator()
                            : Icon(
                                CupertinoIcons.photo_on_rectangle,
                                size: 26,
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              )
                      : CupertinoHomePageIconArtwork(
                          icon: widget.icon,
                          image: widget.image,
                          size: 56,
                        )
                : Padding(
                    padding: const EdgeInsets.all(4),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/page_avatars/$artwork.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    const gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 4,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
    );
    const gridPadding = EdgeInsets.fromLTRB(20, 18, 20, 28);
    if (widget.scrollController != null) {
      return CustomScrollView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(
            child: CoveModalHeader(title: '选择图标', showDragHandle: true),
          ),
          SliverPadding(
            padding: gridPadding,
            sliver: SliverGrid.builder(
              gridDelegate: gridDelegate,
              itemCount: artworks.length + 1,
              itemBuilder: buildArtwork,
            ),
          ),
        ],
      );
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        children: [
          const CoveModalHeader(title: '选择图标', showDragHandle: true),
          Expanded(
            child: GridView.builder(
              padding: gridPadding,
              gridDelegate: gridDelegate,
              itemCount: artworks.length + 1,
              itemBuilder: buildArtwork,
            ),
          ),
        ],
      ),
    );
  }
}
