import 'dart:math' as math;

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../theme.dart';
import '../../../domain/coding_flow_file.dart';
import 'coding_flow_session_store.dart';
import 'coding_flow_shape_painter.dart';

/// フロー図作成専用ペイン（S16 §2.2.12／基本設計 22）。
class CodingFlowEditorPane extends StatefulWidget {
  const CodingFlowEditorPane({
    super.key,
    required this.session,
    required this.fontSize,
    required this.onContentChanged,
    required this.onSaveRequested,
  });

  final CodingFlowTabSession session;
  final double fontSize;
  final ValueChanged<String> onContentChanged;
  final VoidCallback onSaveRequested;

  @override
  State<CodingFlowEditorPane> createState() => _CodingFlowEditorPaneState();
}

enum _InlineEditTargetKind { node, link }

final class _InlineEditTarget {
  const _InlineEditTarget.node(this.id) : kind = _InlineEditTargetKind.node;
  const _InlineEditTarget.link(this.id) : kind = _InlineEditTargetKind.link;

  final _InlineEditTargetKind kind;
  final String id;
}

class _CodingFlowEditorPaneState extends State<CodingFlowEditorPane> {
  static const Duration _doubleTapThreshold = Duration(milliseconds: 320);

  CodingFlowController? _boundController;
  CodingFlowEditing? _boundEditing;

  String? _selectedLinkId;
  _InlineEditTarget? _inlineTarget;
  final TextEditingController _inlineController = TextEditingController();
  final FocusNode _inlineFocusNode = FocusNode(
    debugLabel: 'CodingFlowInlineEditor',
  );

  String? _lastTapKey;
  DateTime? _lastTapAt;
  Size _viewportSize = Size.zero;
  bool _fitScheduled = false;

  CodingFlowController get _controller => widget.session.controller;
  CodingFlowEditing get _editing => widget.session.editing;

  @override
  void initState() {
    super.initState();
    _bindSession();
  }

  @override
  void didUpdateWidget(covariant CodingFlowEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(_boundController, _controller) ||
        !identical(_boundEditing, _editing)) {
      _cancelInlineEdit();
      _selectedLinkId = null;
      _bindSession();
    }
  }

  void _bindSession() {
    _unbindSession();
    _boundController = _controller;
    _boundEditing = _editing;
    if (!widget.session.hasError) {
      _boundController!.documentChanges.addListener(_onDocumentChanged);
      _boundEditing!.addListener(_onEditingChanged);
    }
  }

  void _unbindSession() {
    _boundController?.documentChanges.removeListener(_onDocumentChanged);
    _boundEditing?.removeListener(_onEditingChanged);
    _boundController = null;
    _boundEditing = null;
  }

  @override
  void dispose() {
    _unbindSession();
    _inlineController.dispose();
    _inlineFocusNode.dispose();
    super.dispose();
  }

  void _onEditingChanged() {
    if (!mounted) return;
    if (_editing.selectedIds.isNotEmpty && _selectedLinkId != null) {
      _selectedLinkId = null;
    }
    setState(() {});
  }

  void _onDocumentChanged() {
    if (!mounted) return;
    final session = widget.session;
    if (session.hasError || session.isApplyingExternal) return;
    if (_selectedLinkId != null && !_controller.linkExists(_selectedLinkId!)) {
      _selectedLinkId = null;
    }
    if (_inlineTarget case final target?) {
      final exists = target.kind == _InlineEditTargetKind.node
          ? _controller.componentExists(target.id)
          : _controller.linkExists(target.id);
      if (!exists) {
        _inlineTarget = null;
      }
    }
    final encoded = CodingFlowFile.encode(_controller);
    if (encoded != session.lastSyncedContent) {
      session.lastSyncedContent = encoded;
      widget.onContentChanged(encoded);
    }
    setState(() {});
  }

  bool _registerTapAndCheckDouble(String tapKey) {
    final now = DateTime.now();
    final isDouble =
        _lastTapKey == tapKey &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) <= _doubleTapThreshold;
    if (isDouble) {
      _lastTapKey = null;
      _lastTapAt = null;
      return true;
    }
    _lastTapKey = tapKey;
    _lastTapAt = now;
    return false;
  }

  void _addShape(CodingFlowShapeKind shape) {
    if (widget.session.hasError) return;
    _commitInlineEdit();
    final center = _viewportSize.isEmpty
        ? const Offset(280, 200)
        : _controller.viewportToDiagram(_viewportSize.center(Offset.zero));
    final size = shape.defaultSize;
    var topLeft = Offset(
      (center.dx - size.width / 2).roundToDouble(),
      (center.dy - size.height / 2).roundToDouble(),
    );
    // 連続追加で完全に重ならないよう少しずつずらす
    var guard = 0;
    while (guard < 20 &&
        _controller.components.values.any(
          (c) => (c.position - topLeft).distance < 8,
        )) {
      topLeft += const Offset(20, 20);
      guard++;
    }
    late final String id;
    _editing.transaction(() {
      id = _controller.addComponent(
        ComponentData<CodingFlowNodeData>(
          position: topLeft,
          size: size,
          minSize: CodingFlowShapeKind.minSize,
          type: shape.id,
          ports: CodingFlowShapeKind.defaultPorts,
          data: CodingFlowNodeData(
            shape: shape,
            text: shape.defaultText,
          ),
        ),
      );
    });
    _selectedLinkId = null;
    _controller.hideAllLinkJoints();
    _editing.select(id);
  }

  bool get _canDelete =>
      !widget.session.hasError &&
      (_editing.selectedIds.isNotEmpty ||
          (_selectedLinkId != null &&
              _controller.linkExists(_selectedLinkId!)));

  void _deleteSelected() {
    if (widget.session.hasError) return;
    _commitInlineEdit();
    if (_editing.selectedIds.isNotEmpty) {
      _editing.deleteSelection();
      return;
    }
    final linkId = _selectedLinkId;
    if (linkId != null && _controller.linkExists(linkId)) {
      _selectedLinkId = null;
      _editing.transaction(() {
        _controller.removeLink(linkId);
      });
    }
  }

  void _fitAll() {
    if (widget.session.hasError || _viewportSize.isEmpty) return;
    _commitInlineEdit();
    codingFitFlowDiagramToViewport(_controller, _viewportSize);
  }

  void _startNodeInlineEdit(String nodeId) {
    if (!_controller.componentExists(nodeId)) return;
    _commitInlineEdit();
    final data = _controller.getComponent(nodeId).data;
    final text = data?.text ?? '';
    setState(() {
      _inlineTarget = _InlineEditTarget.node(nodeId);
      _inlineController.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inlineTarget != null) {
        _inlineFocusNode.requestFocus();
      }
    });
  }

  void _startLinkInlineEdit(String linkId) {
    if (!_controller.linkExists(linkId)) return;
    _commitInlineEdit();
    final text = _controller.getLink(linkId).data?.label ?? '';
    setState(() {
      _inlineTarget = _InlineEditTarget.link(linkId);
      _inlineController.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inlineTarget != null) {
        _inlineFocusNode.requestFocus();
      }
    });
  }

  void _commitInlineEdit() {
    final target = _inlineTarget;
    if (target == null) return;
    final nextText = _inlineController.text;
    _inlineTarget = null;
    if (target.kind == _InlineEditTargetKind.node) {
      if (_controller.componentExists(target.id)) {
        final current =
            _controller.getComponent(target.id).data ??
            const CodingFlowNodeData(shape: CodingFlowShapeKind.process);
        if (current.text != nextText) {
          _editing.transaction(() {
            _controller.setComponentData(
              target.id,
              current.copyWith(text: nextText),
            );
          });
        }
      }
    } else {
      if (_controller.linkExists(target.id)) {
        final trimmed = nextText.trim();
        final current = _controller.getLink(target.id).data?.label ?? '';
        if (current != trimmed) {
          _editing.transaction(() {
            _controller.setLinkData(
              target.id,
              trimmed.isEmpty ? null : CodingFlowLinkData(label: trimmed),
            );
          });
        }
      }
    }
    if (mounted) setState(() {});
  }

  void _cancelInlineEdit() {
    if (_inlineTarget == null) return;
    setState(() {
      _inlineTarget = null;
    });
  }

  KeyEventResult _handleInlineKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // 日本語 IME 変換中の Enter / Esc は変換確定・取消に譲る
    if (_inlineController.value.isComposingRangeValid) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final primary = keys.isMetaPressed || keys.isControlPressed;
    if (primary && event.logicalKey == LogicalKeyboardKey.keyS) {
      _commitInlineEdit();
      widget.onSaveRequested();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _cancelInlineEdit();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (keys.isShiftPressed) {
        final value = _inlineController.value;
        final sel = value.selection;
        final start = sel.isValid ? sel.start : value.text.length;
        final end = sel.isValid ? sel.end : value.text.length;
        final next = value.text.replaceRange(start, end, '\n');
        _inlineController.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: start + 1),
        );
        return KeyEventResult.handled;
      }
      _commitInlineEdit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleCanvasExtraKeys(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (_inlineTarget != null) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final primary = keys.isMetaPressed || keys.isControlPressed;
    if (primary && event.logicalKey == LogicalKeyboardKey.keyS) {
      widget.onSaveRequested();
      return KeyEventResult.handled;
    }
    if (!primary &&
        (event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.backspace)) {
      final linkId = _selectedLinkId;
      if (_editing.selectedIds.isEmpty &&
          linkId != null &&
          _controller.linkExists(linkId)) {
        _deleteSelected();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _scheduleInitialFitIfNeeded(Size size) {
    if (!widget.session.needsInitialFit || _fitScheduled) return;
    if (!size.isFinite || size.width <= 0 || size.height <= 0) return;
    _fitScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitScheduled = false;
      if (!mounted || !widget.session.needsInitialFit) return;
      if (_viewportSize.isEmpty) return;
      widget.session.needsInitialFit = false;
      codingFitFlowDiagramToViewport(_controller, _viewportSize);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.hasError) {
      return _buildLoadErrorView(context, widget.session.loadError!);
    }
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildToolbar(context, scheme),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
              _scheduleInitialFitIfNeeded(_viewportSize);
              return Focus(
                onKeyEvent: _handleCanvasExtraKeys,
                child: DiagramShortcuts<CodingFlowNodeData, CodingFlowLinkData>(
                  editing: _editing,
                  autofocus: true,
                  child: ColoredBox(
                    color: colors.editorBackground,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        DiagramEditor<CodingFlowNodeData, CodingFlowLinkData>(
                          controller: _controller,
                          editing: _editing,
                          portHitSize: 28,
                          portBuilder: (context, node, port) =>
                              _buildPortHandle(context, scheme),
                          componentBuilder: (context, node) =>
                              _buildNode(context, node, scheme),
                          componentOverlayBuilder: (context, node) =>
                              _buildNodeOverlay(context, node, scheme),
                          linkWidgetBuilder: (context, link) =>
                              _buildLinkOverlay(context, link, scheme, colors),
                          onCanvasTap: () {
                            _commitInlineEdit();
                            _selectedLinkId = null;
                            _controller.hideAllLinkJoints();
                            _editing.clearSelection();
                            setState(() {});
                          },
                          onComponentTap: (id) {
                            _commitInlineEdit();
                            _selectedLinkId = null;
                            _controller.hideAllLinkJoints();
                            final additive =
                                HardwareKeyboard.instance.isShiftPressed;
                            if (!additive &&
                                _registerTapAndCheckDouble('node:$id')) {
                              _editing.select(id);
                              _startNodeInlineEdit(id);
                              return;
                            }
                            _editing.select(id, additive: additive);
                          },
                          onLinkTapUp: (linkId, _) {
                            _commitInlineEdit();
                            _editing.clearSelection();
                            _selectedLinkId = linkId;
                            if (_registerTapAndCheckDouble('link:$linkId')) {
                              _startLinkInlineEdit(linkId);
                              return;
                            }
                            setState(() {});
                          },
                        ),
                        if (_inlineTarget != null)
                          _buildInlineEditorOverlay(context, scheme, colors),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, ColorScheme scheme) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: scheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final shape in CodingFlowShapeKind.values)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: OutlinedButton.icon(
                  onPressed: () => _addShape(shape),
                  icon: CodingFlowShapeMiniIcon(shape: shape),
                  label: Text(
                    shape.label,
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(height: 20, child: VerticalDivider(width: 1)),
            ),
            IconButton(
              tooltip: '元に戻す（⌘Z / Ctrl+Z）',
              onPressed: _editing.canUndo
                  ? () {
                      _commitInlineEdit();
                      _editing.undo();
                    }
                  : null,
              icon: const Icon(Icons.undo, size: 18),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: 'やり直し（⌘⇧Z / Ctrl+⇧Z / Ctrl+Y）',
              onPressed: _editing.canRedo
                  ? () {
                      _commitInlineEdit();
                      _editing.redo();
                    }
                  : null,
              icon: const Icon(Icons.redo, size: 18),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: '選択を削除（Delete）',
              onPressed: _canDelete ? _deleteSelected : null,
              icon: const Icon(Icons.delete_outline, size: 18),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: _controller.components.isEmpty ? null : _fitAll,
              icon: const Icon(Icons.fit_screen_outlined, size: 16),
              label: const Text('全体表示', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPortHandle(BuildContext context, ColorScheme scheme) {
    return DiagramPortHandle<CodingFlowNodeData, CodingFlowLinkData>(
      color: scheme.primary,
      diameter: 10,
      routing: LinkRouting.orthogonal,
      linkStyle: CodingFlowFile.defaultLinkStyle,
    );
  }

  Widget _buildNode(
    BuildContext context,
    ComponentData<CodingFlowNodeData> node,
    ColorScheme scheme,
  ) {
    final data =
        node.data ??
        const CodingFlowNodeData(shape: CodingFlowShapeKind.process);
    final selected = _editing.selectedIds.contains(node.id);
    final editingThis =
        _inlineTarget?.kind == _InlineEditTargetKind.node &&
        _inlineTarget?.id == node.id;
    final pad = CodingFlowShapePainter.contentPadding(data.shape, node.size);
    final innerHeight = math.max(
      16.0,
      node.size.height - pad.top - pad.bottom,
    );
    final fontSize = (widget.fontSize - 1).clamp(11.0, 16.0);
    final maxLines = math.max(1, (innerHeight / (fontSize * 1.3)).floor());

    return CustomPaint(
      painter: CodingFlowShapePainter(
        shape: data.shape,
        fillColor: scheme.surfaceContainerLow,
        borderColor: selected ? scheme.primary : scheme.outline,
        borderWidth: selected ? 2.2 : 1.5,
      ),
      child: Padding(
        padding: pad,
        child: Center(
          child: editingThis
              ? const SizedBox.shrink()
              : Text(
                  data.text,
                  textAlign: TextAlign.center,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fontSize,
                    height: 1.25,
                    color: scheme.onSurface,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildNodeOverlay(
    BuildContext context,
    ComponentData<CodingFlowNodeData> node,
    ColorScheme scheme,
  ) {
    final selected = _editing.selectedIds.contains(node.id);
    if (!selected || _inlineTarget != null) {
      return const SizedBox.shrink();
    }
    return Positioned(
      right: -5,
      bottom: -5,
      width: 12,
      height: 12,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeDownRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => _editing.beginTransaction(),
          onPanUpdate: (details) {
            if (details.delta == Offset.zero) return;
            _controller.resizeComponent(
              node.id,
              details.delta / _controller.canvasScale,
            );
          },
          onPanEnd: (_) => _editing.endTransaction(),
          onPanCancel: () => _editing.endTransaction(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border.all(color: scheme.primary, width: 1.8),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLinkOverlay(
    BuildContext context,
    LinkData<CodingFlowLinkData> link,
    ColorScheme scheme,
    AppColors colors,
  ) {
    final isSelected = _selectedLinkId == link.id;
    final editingThis =
        _inlineTarget?.kind == _InlineEditTargetKind.link &&
        _inlineTarget?.id == link.id;
    final label = link.data?.label ?? '';
    if (!isSelected && (label.isEmpty || editingThis)) {
      return const SizedBox.shrink();
    }
    final midViewport = _controller.diagramToViewport(link.pointAt(0.5));

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (isSelected)
          IgnorePointer(
            child: CustomPaint(
              painter: _SelectedLinkHighlightPainter(
                link: link,
                position: _controller.canvasPosition,
                scale: _controller.canvasScale,
                color: scheme.primary,
              ),
            ),
          ),
        if (label.isNotEmpty && !editingThis)
          Positioned(
            left: midViewport.dx,
            top: midViewport.dy,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _commitInlineEdit();
                  _editing.clearSelection();
                  _selectedLinkId = link.id;
                  _controller.hideAllLinkJoints();
                  link.showJoints();
                  if (_registerTapAndCheckDouble('link:${link.id}')) {
                    _startLinkInlineEdit(link.id);
                    return;
                  }
                  setState(() {});
                },
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.editorBackground,
                    border: Border.all(
                      color: isSelected ? scheme.primary : scheme.outlineVariant,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInlineEditorOverlay(
    BuildContext context,
    ColorScheme scheme,
    AppColors colors,
  ) {
    final target = _inlineTarget!;
    final scale = _controller.canvasScale;
    if (target.kind == _InlineEditTargetKind.node) {
      if (!_controller.componentExists(target.id)) {
        return const SizedBox.shrink();
      }
      final node = _controller.getComponent(target.id);
      final topLeft = _controller.diagramToViewport(node.position);
      final width = math.max(100.0, node.size.width * scale);
      final height = math.max(36.0, node.size.height * scale);
      return Positioned(
        left: topLeft.dx,
        top: topLeft.dy,
        width: width,
        height: height,
        child: Material(
          color: Colors.transparent,
          child: Center(
            child: Container(
              margin: const EdgeInsets.all(4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.primary, width: 1.5),
                borderRadius: BorderRadius.circular(4),
              ),
              child: TextField(
                controller: _inlineController,
                focusNode: _inlineFocusNode..onKeyEvent = _handleInlineKeyEvent,
                maxLines: null,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: ((widget.fontSize - 1) * scale).clamp(11.0, 18.0),
                  color: scheme.onSurface,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onTapOutside: (_) => _commitInlineEdit(),
              ),
            ),
          ),
        ),
      );
    }

    if (!_controller.linkExists(target.id)) {
      return const SizedBox.shrink();
    }
    final link = _controller.getLink(target.id);
    final mid = _controller.diagramToViewport(link.pointAt(0.5));
    const boxW = 160.0;
    return Positioned(
      left: mid.dx - boxW / 2,
      top: mid.dy - 18,
      width: boxW,
      child: Material(
        elevation: 2,
        borderRadius: BorderRadius.circular(4),
        color: scheme.surface,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.primary, width: 1.5),
            borderRadius: BorderRadius.circular(4),
          ),
          child: TextField(
            controller: _inlineController,
            focusNode: _inlineFocusNode..onKeyEvent = _handleInlineKeyEvent,
            maxLines: 2,
            minLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: scheme.onSurface),
            decoration: const InputDecoration(
              hintText: 'ラベル（例: はい）',
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
            onTapOutside: (_) => _commitInlineEdit(),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadErrorView(BuildContext context, String reason) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.error_outline, color: scheme.error),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'フロー図を読み込めません',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  reason,
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Text(
                  '元のファイルを壊さないため、このタブでは編集と保存を無効にしています。',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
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

class _SelectedLinkHighlightPainter extends CustomPainter {
  _SelectedLinkHighlightPainter({
    required LinkData<CodingFlowLinkData> link,
    required this.position,
    required this.scale,
    required this.color,
  }) : stroke = link.createStrokePath(),
       front = link.createMarkerPath(),
       revision = link.revision;

  final Path stroke;
  final Path front;
  final Offset position;
  final double scale;
  final Color color;
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas
      ..save()
      ..translate(position.dx, position.dy)
      ..scale(scale)
      ..drawPath(stroke, paint);
    paint.style = PaintingStyle.fill;
    canvas
      ..drawPath(front, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _SelectedLinkHighlightPainter oldDelegate) {
    return oldDelegate.revision != revision ||
        oldDelegate.position != position ||
        oldDelegate.scale != scale ||
        oldDelegate.color != color;
  }
}
