part of '../pages/coding_assist_page.dart';

class _EditorPane extends StatefulWidget {
  const _EditorPane({
    super.key,
    required this.state,
    required this.controller,
    required this.findController,
    required this.dartLsp,
    required this.swiftLsp,
    required this.clangdLsp,
    required this.minimapCollapsed,
    required this.onToggleMinimap,
    required this.onSave,
    required this.onAlignIndent,
    required this.onWorkspaceSearch,
    required this.onWorkspaceSearchFromClick,
    required this.onToggleAgent,
    required this.onChanged,
    required this.controllerFor,
  });

  final CodingAssistState state;
  final CodeLineEditingController controller;
  final CodeFindController findController;
  final CodingDartLspController dartLsp;
  final CodingSwiftLspController swiftLsp;
  final CodingClangdLspController clangdLsp;
  final bool minimapCollapsed;
  final VoidCallback onToggleMinimap;
  final VoidCallback onSave;
  final void Function(String path, CodeLineEditingController controller)
  onAlignIndent;
  final void Function(CodeLineEditingController controller) onWorkspaceSearch;
  final void Function(CodeLineEditingController controller)
  onWorkspaceSearchFromClick;
  final VoidCallback onToggleAgent;
  final void Function(String path, String value) onChanged;
  final CodeLineEditingController? Function(String path) controllerFor;

  @override
  State<_EditorPane> createState() => _EditorPaneState();
}

class _EditorPaneState extends State<_EditorPane> {
  /// Markdown／マークアップ時のみ有効。タブ切替でリセット。
  bool _previewMode = false;
  bool _draggingFiles = false;
  bool _terminalCollapsed = true;
  double _terminalHeight = CodingTerminalPanel.heightDefault;
  String? _splitPath;
  final List<String> _rightPaths = [];
  double _splitFraction = 0.5;
  bool _rightMinimapCollapsed = false;
  CodeLineEditingController? _rightController;
  CodeFindController? _rightFind;
  final List<CodeFindController> _retiredRightFinds = [];
  final CodingFlowSessionStore _flowSessions = CodingFlowSessionStore();

  /// 今フレームで CodeEditor に渡しているコントローラ。
  /// 分割で左右を入れ替えるフレームは両方 null にし、破棄後の次フレームで付ける。
  CodeLineEditingController? _shownLeftController;
  CodeLineEditingController? _shownRightController;
  bool _deferEditorMount = false;

  /// このフレームで表示をやめたコントローラ。破棄はフレーム末なので、次のフレームまで付けない。
  final Set<CodeLineEditingController> _releasedControllers = {};
  var _releaseClearScheduled = false;

  /// 右のファイルが選択されたフレームだけ、左に残すパス。
  String? _holdLeft;
  CodeFindController? _holdFind;
  CodeLineEditingController? _holdFindTarget;
  bool _restoreLeftScheduled = false;

  /// 分割ボタンの対象が右のファイルか。右のタブを選んでいるあいだ true。
  bool _selectionOnRight = false;

  /// 右へ移した直後の左切替では、右の選択を維持する。
  bool _retainRightSelection = false;

  CodingAssistState get state => widget.state;
  CodeLineEditingController get controller => widget.controller;
  CodeFindController get findController => widget.findController;
  bool get minimapCollapsed => widget.minimapCollapsed;
  VoidCallback get onToggleMinimap => widget.onToggleMinimap;
  VoidCallback get onSave => widget.onSave;
  void Function(String path, CodeLineEditingController controller)
  get onAlignIndent => widget.onAlignIndent;
  void Function(CodeLineEditingController controller) get onWorkspaceSearch =>
      widget.onWorkspaceSearch;
  void Function(CodeLineEditingController controller)
  get onWorkspaceSearchFromClick => widget.onWorkspaceSearchFromClick;
  VoidCallback get onToggleAgent => widget.onToggleAgent;
  void Function(String path, String value) get onChanged => widget.onChanged;

  @override
  void initState() {
    super.initState();
    _shownLeftController = widget.controller;
    _flowSessions.syncOpenTabs(widget.state.openTabs);
  }

  @override
  void didUpdateWidget(covariant _EditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _flowSessions.syncOpenTabs(widget.state.openTabs);
    final path = widget.state.activeTabPath;
    final oldPath = oldWidget.state.activeTabPath;
    if (path != oldPath) {
      _previewMode = false;
    } else if (_previewMode &&
        !CodingMarkupPreview.isPreviewablePath(
          path,
          workspaceKind: widget.state.index?.kind,
        )) {
      _previewMode = false;
    }
    // 検索ヒット表示時はプレビューを閉じ、エディタで該当箇所を見せる
    if (widget.state.revealLine != null && _previewMode) {
      _previewMode = false;
    }
    _applySplitPolicy(oldWidget);
    _syncHoldFind();
    _syncRightEditor();
    _syncShownEditors();
  }

  /// 左右が同じコントローラを引き継ぐフレームでは CodeEditor を外す。
  void _syncShownEditors() {
    if (_deferEditorMount) return;
    final left = _optionalLeftController;
    final right = splitController;
    _releaseShown(_shownLeftController, left);
    _releaseShown(_shownRightController, right);
    final blocked =
        _releasedControllers.contains(left) ||
        (right != null && _releasedControllers.contains(right));
    if (blocked ||
        CodingEditorSplit.mountConflicts(
          nextLeft: left,
          nextRight: right,
          shownLeft: _shownLeftController,
          shownRight: _shownRightController,
        )) {
      _deferEditorMount = true;
      _markReleased(_shownLeftController);
      _markReleased(_shownRightController);
      _shownLeftController = null;
      _shownRightController = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _deferEditorMount = false;
          _releasedControllers.clear();
          final nextLeft = _optionalLeftController;
          final nextRight = splitController;
          _shownLeftController = nextLeft;
          _shownRightController =
              nextRight != null && identical(nextRight, nextLeft)
              ? null
              : nextRight;
        });
      });
      return;
    }
    _shownLeftController = left;
    _shownRightController = right;
  }

  void _releaseShown(
    CodeLineEditingController? previous,
    CodeLineEditingController? next,
  ) {
    if (previous == null || identical(previous, next)) return;
    _markReleased(previous);
  }

  void _markReleased(CodeLineEditingController? controller) {
    if (controller == null) return;
    _releasedControllers.add(controller);
    if (_releaseClearScheduled) return;
    _releaseClearScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _releasedControllers.clear();
      _releaseClearScheduled = false;
    });
  }

  @override
  void dispose() {
    _flowSessions.dispose();
    _disposeRightFind(_rightFind);
    _disposeRightFind(_holdFind);
    for (final find in _retiredRightFinds) {
      find.dispose();
    }
    _retiredRightFinds.clear();
    super.dispose();
  }

  /// 分割対象になり得るタブパス（フロー図は右ビューに出さない）。
  List<String> get _openPaths => [
    for (final tab in state.openTabs)
      if (!tab.flowDiagram) tab.relativePath,
  ];

  /// 左右が別ファイルのときだけ右ペインを出す。
  ///
  /// 右のファイルを選び直したフレームは、左を戻すまで右を出したままにする。
  String? get splitPath {
    final split = _splitPath;
    if (split == null || !_openPaths.contains(split)) return null;
    if (!_rightPaths.contains(split) || _openPaths.length < 2) return null;
    final left = _displayLeftPath;
    if (left != null && left == split) return null;
    return split;
  }

  String? get _displayLeftPath {
    final active = state.activeTabPath;
    if (active == null) return null;
    if (!_rightPaths.contains(active)) return active;
    final hold = _holdLeft;
    if (hold != null &&
        hold != active &&
        _openPaths.contains(hold) &&
        !_rightPaths.contains(hold)) {
      return hold;
    }
    return null;
  }

  bool get _showingHeldLeft {
    final left = _displayLeftPath;
    final active = state.activeTabPath;
    return left != null && active != null && left != active;
  }

  CodeLineEditingController? get _optionalLeftController {
    final path = _displayLeftPath;
    if (path == null) return null;
    if (_isImageTab(path) || _isFlowTab(path)) return null;
    if (path == state.activeTabPath) return widget.controller;
    return widget.controllerFor(path);
  }

  CodeFindController get _displayLeftFind {
    if (_showingHeldLeft && _holdFind != null) return _holdFind!;
    return findController;
  }

  CodeLineEditingController? get splitController =>
      splitPath == null ? null : _rightController;

  /// ⌘W。右を選択中ならそのファイル。そうでなければ左。
  String? get shortcutClosePath {
    if (_selectionOnRight) {
      final split = splitPath;
      if (split != null) return split;
    }
    return state.activeTabPath;
  }

  void _applySplitPolicy(_EditorPane oldWidget) {
    final active = widget.state.activeTabPath;
    final paths = _openPaths;
    _rightPaths.removeWhere((path) => !paths.contains(path));
    if (active == null || paths.length < 2 || _rightPaths.isEmpty) {
      _rightPaths.clear();
      _splitPath = null;
      _holdLeft = null;
      _selectionOnRight = false;
      _retainRightSelection = false;
      return;
    }
    final previousShown = _splitPath;
    if (_splitPath == null || !_rightPaths.contains(_splitPath)) {
      _splitPath = _rightPaths.last;
      if (_selectionOnRight && previousShown != _splitPath) {
        _selectionOnRight = false;
      }
    }
    if (_rightPaths.contains(active)) {
      _splitPath = active;
      _selectionOnRight = true;
      final keep = CodingEditorSplit.leftCandidate(
        openPaths: paths,
        rightPaths: _rightPaths,
        prefer: _holdLeft ?? oldWidget.state.activeTabPath,
      );
      _holdLeft = keep;
      if (keep != null) _restoreLeft(keep);
      return;
    }
    if (_retainRightSelection) {
      _retainRightSelection = false;
    } else if (oldWidget.state.activeTabPath != active) {
      _selectionOnRight = false;
    }
    _holdLeft = null;
  }

  void _restoreLeft(String path) {
    if (_restoreLeftScheduled) return;
    _restoreLeftScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreLeftScheduled = false;
      if (!mounted) return;
      if (widget.state.activeTabPath == path) return;
      if (!_rightPaths.contains(widget.state.activeTabPath)) return;
      context.read<CodingAssistBloc>().add(
        CodingAssistSelectTabRequested(path),
      );
    });
  }

  void _syncHoldFind() {
    if (!_showingHeldLeft) {
      _retireHoldFind();
      return;
    }
    final editor = widget.controllerFor(_holdLeft!);
    if (editor == null) {
      _retireHoldFind();
      return;
    }
    if (identical(_holdFindTarget, editor) && _holdFind != null) return;
    _retireHoldFind();
    _holdFindTarget = editor;
    _holdFind = CodeFindController(editor);
  }

  void _retireHoldFind() {
    final find = _holdFind;
    _holdFind = null;
    _holdFindTarget = null;
    if (find == null) return;
    _retiredRightFinds.add(find);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_retiredRightFinds.contains(find)) return;
      _retiredRightFinds.remove(find);
      if (identical(find, _holdFind) || identical(find, _rightFind)) return;
      find.dispose();
    });
  }

  void _syncRightEditor() {
    final split = splitPath;
    if (split == null) {
      _releaseRightEditor();
      return;
    }
    final next = widget.controllerFor(split);
    if (next == null) {
      _releaseRightEditor();
      return;
    }
    if (identical(_rightController, next) && _rightFind != null) return;
    _releaseRightEditor();
    _rightController = next;
    _rightFind = CodeFindController(next);
  }

  void _releaseRightEditor() {
    final find = _rightFind;
    _rightFind = null;
    _rightController = null;
    if (find == null) return;
    _retiredRightFinds.add(find);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_retiredRightFinds.contains(find)) return;
      _retiredRightFinds.remove(find);
      if (identical(find, _rightFind)) return;
      find.dispose();
    });
  }

  void _disposeRightFind(CodeFindController? find) {
    if (find == null) return;
    find.dispose();
  }

  void _toggleSplit() {
    if (_selectionOnRight) {
      final current = splitPath;
      if (current != null) {
        _moveSelectionBackToLeft(current);
        return;
      }
      _selectionOnRight = false;
    }
    final active = _displayLeftPath ?? state.activeTabPath;
    if (active == null || _isFlowTab(active) || _openPaths.length < 2) return;
    final next = CodingEditorSplit.moveToRight(
      current: active,
      rightPaths: _rightPaths,
      openPaths: _openPaths,
    );
    if (next == null) return;
    final left = next.left;
    setState(() {
      _rightPaths
        ..clear()
        ..addAll(next.rightPaths);
      _splitPath = next.shown;
      _holdLeft = next.left;
      _selectionOnRight = true;
      _retainRightSelection = left != null && left != active;
      _syncHoldFind();
      _syncRightEditor();
      _syncShownEditors();
    });
    if (left != null && left != active) {
      context.read<CodingAssistBloc>().add(
        CodingAssistSelectTabRequested(left),
      );
    }
  }

  void _moveSelectionBackToLeft(String current) {
    final back = CodingEditorSplit.moveBackToLeft(
      current: current,
      shown: _splitPath,
      rightPaths: _rightPaths,
      openPaths: _openPaths,
    );
    if (back == null) return;
    setState(() {
      _rightPaths
        ..clear()
        ..addAll(back.rightPaths);
      _splitPath = back.shown;
      _selectionOnRight = false;
      _retainRightSelection = false;
      _holdLeft = null;
      _syncHoldFind();
      _syncRightEditor();
      _syncShownEditors();
    });
    context.read<CodingAssistBloc>().add(
      CodingAssistSelectTabRequested(current),
    );
  }

  Future<void> _showTabContextMenu(
    BuildContext context,
    Offset globalPosition,
    CodingOpenTab tab,
  ) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: const [
        PopupMenuItem(value: 'reveal', child: Text('メニューで表示')),
        PopupMenuItem(value: 'rename', child: Text('RENAME')),
      ],
    );
    if (selected == null || !context.mounted) return;
    final bloc = context.read<CodingAssistBloc>();
    if (selected == 'reveal') {
      if (codingIsExternalTabPath(tab.relativePath)) return;
      bloc.add(CodingAssistRevealInTreeRequested(tab.relativePath));
      return;
    }
    if (selected == 'rename') {
      if (codingIsExternalTabPath(tab.relativePath)) return;
      final name = await _promptCodingEntryName(
        context,
        title: 'RENAME',
        hint: p.basename(tab.relativePath),
        initialValue: p.basename(tab.relativePath),
        confirmLabel: 'RENAME',
      );
      if (name == null || !context.mounted) return;
      bloc.add(
        CodingAssistRenamePathRequested(
          relativePath: tab.relativePath,
          isDirectory: false,
          newName: name,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // エディタ部の上端まで広げられる（従来の 55% 上限を撤廃）。
        final maxTerminal =
            (constraints.maxHeight -
                    CodingTerminalPanel.editorFloorWhenMaximized)
                .clamp(CodingTerminalPanel.heightMin, constraints.maxHeight);
        final terminalH = _terminalHeight.clamp(
          CodingTerminalPanel.heightMin,
          maxTerminal,
        );
        final terminalCwd =
            state.workspaceRoot ??
            CodingTerminalShell.defaultWorkingDirectory();

        return DropTarget(
          onDragEntered: (_) => setState(() => _draggingFiles = true),
          onDragExited: (_) => setState(() => _draggingFiles = false),
          onDragDone: (details) {
            setState(() => _draggingFiles = false);
            final paths = [
              for (final file in details.files)
                if (file.path.trim().isNotEmpty) file.path,
            ];
            if (paths.isEmpty) return;
            context.read<CodingAssistBloc>().add(
              CodingAssistDroppedFilesRequested(paths),
            );
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: _draggingFiles
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : null,
            ),
            child: Column(
              children: [
                Expanded(
                  child: state.workspaceRoot == null && state.openTabs.isEmpty
                      ? const Center(child: Text('左の「フォルダを開く」からプロジェクトフォルダを選択'))
                      : _buildEditorBody(context),
                ),
                CodingTerminalPanel(
                  workingDirectory: terminalCwd,
                  flutterWorkspace:
                      state.index?.kind == CodingWorkspaceKind.flutter,
                  platformioWorkspace:
                      state.index?.kind == CodingWorkspaceKind.platformio,
                  platformioTargets: widget.clangdLsp.project?.envs ?? const [],
                  platformioEnv: widget.clangdLsp.env,
                  onPlatformioEnvChanged: widget.clangdLsp.selectEnv,
                  onPlatformioReload: widget.clangdLsp.reloadIni,
                  collapsed: _terminalCollapsed,
                  height: terminalH,
                  onToggleCollapsed: () =>
                      setState(() => _terminalCollapsed = !_terminalCollapsed),
                  onHeightDrag: (delta) {
                    setState(() {
                      _terminalHeight = (_terminalHeight + delta).clamp(
                        CodingTerminalPanel.heightMin,
                        maxTerminal,
                      );
                    });
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  CodingOpenTab? _tabFor(String? path) {
    if (path == null) return null;
    return state.openTabs.where((tab) => tab.relativePath == path).firstOrNull;
  }

  bool _isImageTab(String? path) => _tabFor(path)?.imagePreview == true;

  bool _isFlowTab(String? path) => _tabFor(path)?.flowDiagram == true;

  /// アクティブなフロー図タブが破損しており保存不可か。
  bool isFlowLoadError(String? path) => _flowSessions.hasLoadError(path);

  String? _absolutePathFor(String path) {
    return codingEditorAbsolutePath(
      tabPath: path,
      folders: state.workspaceFolders,
      workspaceRoot: state.workspaceRoot,
    );
  }

  Widget _buildEditorBody(BuildContext context) {
    if (state.openTabs.isEmpty) {
      return Center(
        child: Text(
          state.workspaceRoot == null ? 'ファイルをドロップして開く' : '左のファイル一覧からファイルを開く',
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);
    final highlight = CodingSyntax.themeForPath(
      state.activeTabPath,
      dark: dark,
    );
    // ソース本体色。行番号ガターは別色（indicatorBuilder）。
    final bg = colors.editorBackground;
    final workspaceKind = state.index?.kind;
    final previewKind = CodingMarkupPreview.kindForPath(
      state.activeTabPath,
      workspaceKind: workspaceKind,
    );
    final imageTab = _isImageTab(state.activeTabPath);
    final flowTab = _isFlowTab(state.activeTabPath);
    final flowError =
        flowTab && _flowSessions.hasLoadError(state.activeTabPath);
    final showPreviewToggle = previewKind != null && !imageTab && !flowTab;
    final inPreview =
        _previewMode && previewKind != null && !imageTab && !flowTab;
    final novelTxt =
        !flowTab &&
        workspaceKind == CodingWorkspaceKind.novel &&
        state.activeTabPath != null &&
        p.extension(state.activeTabPath!).toLowerCase() == '.txt';
    final hasAttachableTabs = state.openTabs.any(
      (t) => !t.imagePreview && !t.flowDiagram,
    );

    return Column(
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 4, right: 4),
                  children: [
                    for (final tab in state.openTabs)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: GestureDetector(
                          onSecondaryTapDown: (details) => _showTabContextMenu(
                            context,
                            details.globalPosition,
                            tab,
                          ),
                          child: InputChip(
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  p.basename(tab.relativePath),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                if (tab.dirty) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            selected: _selectionOnRight
                                ? tab.relativePath == splitPath
                                : tab.relativePath == _displayLeftPath,
                            avatar: _rightPaths.contains(tab.relativePath)
                                ? const Icon(Icons.vertical_split, size: 14)
                                : null,
                            onSelected: (_) {
                              if (_rightPaths.contains(tab.relativePath)) {
                                setState(() {
                                  _splitPath = tab.relativePath;
                                  _selectionOnRight = true;
                                  _syncRightEditor();
                                  _syncShownEditors();
                                });
                                return;
                              }
                              setState(() => _selectionOnRight = false);
                              context.read<CodingAssistBloc>().add(
                                CodingAssistSelectTabRequested(
                                  tab.relativePath,
                                ),
                              );
                            },
                            onDeleted: () =>
                                context.read<CodingAssistBloc>().add(
                                  CodingAssistCloseTabRequested(
                                    tab.relativePath,
                                  ),
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              if (showPreviewToggle)
                IconButton(
                  tooltip: inPreview
                      ? 'エディタ表示に戻す'
                      : '${CodingMarkupPreview.buttonLabel(previewKind)}のビュー表示',
                  onPressed: () => setState(() => _previewMode = !_previewMode),
                  icon: Icon(
                    inPreview
                        ? Icons.edit_note_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  isSelected: inPreview,
                ),
              if (novelTxt && !inPreview)
                IconButton(
                  tooltip: 'ルビを挿入（なろう記法）',
                  onPressed: () => _insertNovelRuby(context),
                  icon: const Icon(Icons.translate_outlined, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              if (!flowTab) ...[
                IconButton(
                  tooltip: '今開いているファイルをAgentに取り込み',
                  onPressed: state.activeTabPath == null || imageTab
                      ? null
                      : () =>
                            _attachOpenFilesToPrompt(context, activeOnly: true),
                  icon: const Icon(Icons.description_outlined, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: '開いているすべてのファイルをAgentに取り込み',
                  onPressed: !hasAttachableTabs
                      ? null
                      : () => _attachOpenFilesToPrompt(
                          context,
                          activeOnly: false,
                        ),
                  icon: const Icon(Icons.library_books_outlined, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
              IconButton(
                tooltip: 'ディスクから再読込（このタブのみ・未保存は破棄）',
                onPressed: state.activeTabPath == null
                    ? null
                    : () => context.read<CodingAssistBloc>().add(
                        const CodingAssistReloadActiveTabFromDiskRequested(),
                      ),
                icon: const Icon(Icons.refresh, size: 20),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: '保存',
                onPressed: state.activeTabPath == null || imageTab || flowError
                    ? null
                    : () => context.read<CodingAssistBloc>().add(
                        CodingAssistSaveTabRequested(state.activeTabPath!),
                      ),
                icon: const Icon(Icons.save_outlined, size: 20),
                visualDensity: VisualDensity.compact,
              ),
              if (!flowTab && _openPaths.length >= 2)
                IconButton(
                  tooltip: _selectionOnRight
                      ? '選択中のファイルを左側に戻す'
                      : splitPath == null
                      ? '選択中のファイルを右側に表示'
                      : '選択中のファイルを右側へ移す',
                  onPressed: _toggleSplit,
                  icon: const Icon(Icons.vertical_split, size: 20),
                  visualDensity: VisualDensity.compact,
                  isSelected: splitPath != null,
                ),
              IconButton(
                tooltip: 'ショートカット一覧',
                onPressed: () => showCodingAssistShortcutHelp(context),
                icon: const Icon(Icons.keyboard_alt_outlined, size: 20),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        if (_stagedPatchForActiveTab case final staged?)
          _StagedPatchReviewBanner(patch: staged),
        Expanded(
          child: ColoredBox(
            color: bg,
            child: _buildEditorSurface(
              inPreview: inPreview,
              previewKind: previewKind,
              dark: dark,
              highlight: highlight,
            ),
          ),
        ),
      ],
    );
  }

  CodingProposedPatch? get _stagedPatchForActiveTab {
    final path = state.activeTabPath?.replaceAll('\\', '/');
    if (path == null) return null;
    for (final patch in state.pendingPatches) {
      if (patch.isStaged && patch.relativePath.replaceAll('\\', '/') == path) {
        return patch;
      }
    }
    return null;
  }

  /// 新旧本文が揃っている staged だけインライン差分表示。
  CodingProposedPatch? _stagedPatchForInlineDiff(String? path) {
    final normalized = path?.replaceAll('\\', '/');
    if (normalized == null) return null;
    for (final patch in state.pendingPatches) {
      if (!patch.isStaged) continue;
      if (patch.relativePath.replaceAll('\\', '/') != normalized) continue;
      if (patch.stagedBeforeContent == null ||
          patch.stagedAfterContent == null) {
        return null;
      }
      return patch;
    }
    return null;
  }

  Widget _buildEditorSurface({
    required bool inPreview,
    required CodingPreviewKind? previewKind,
    required bool dark,
    required CodeHighlightTheme? highlight,
  }) {
    final leftPath = _displayLeftPath;
    final leftTab = _tabFor(leftPath);
    final leftController = _optionalLeftController;
    final stagedLeft = _stagedPatchForInlineDiff(leftPath);
    final leftImagePath = leftPath == null ? null : _absolutePathFor(leftPath);
    final left = leftPath == null
        ? const Center(child: Text('左に表示するファイルがありません'))
        : _isImageTab(leftPath)
        ? (leftImagePath == null
              ? const Center(child: Text('画像を表示できません'))
              : CodingImagePreviewPane(
                  absolutePath: leftImagePath,
                  cacheEpoch: state.editorBufferEpoch,
                ))
        : leftTab != null && leftTab.flowDiagram
        ? CodingFlowEditorPane(
            key: ValueKey('flow-editor-$leftPath'),
            session: _flowSessions.sessionFor(leftTab),
            fontSize: state.uiFontSizes.editor,
            onContentChanged: (value) => onChanged(leftPath, value),
            onSaveRequested: onSave,
          )
        : leftController == null
        ? const Center(child: Text('左に表示するファイルがありません'))
        : stagedLeft != null
        ? _StagedInlineDiffView(
            key: ValueKey('staged-diff-${stagedLeft.id}'),
            patch: stagedLeft,
            fontSize: state.uiFontSizes.editor,
          )
        : inPreview && previewKind != null
        ? CodingMarkupPreviewPane(
            kind: previewKind,
            content: leftController.text,
          )
        : _editorHost(
            key: const ValueKey('coding-editor-host'),
            path: leftPath,
            editor: leftController,
            find: _displayLeftFind,
            highlight: highlight,
            dark: dark,
            reveal: true,
            autofocus: true,
            showEditor: identical(_shownLeftController, leftController),
            minimapCollapsed: minimapCollapsed,
            onToggleMinimap: onToggleMinimap,
          );
    final split = splitPath;
    final rightEditor = _rightController;
    final rightFind = _rightFind;
    final showRight =
        !_isFlowTab(leftPath) &&
        split != null &&
        rightEditor != null &&
        rightFind != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const handle = 6.0;
        const minPane = 200.0;
        final span = !width.isFinite
            ? 0.0
            : (width - handle) > 0
            ? width - handle
            : 0.0;
        final leftWidth = !showRight
            ? (width.isFinite ? width : null)
            : span < minPane * 2
            ? span / 2
            : (span * _splitFraction).clamp(minPane, span - minPane);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (leftWidth == null)
              Expanded(child: left)
            else
              SizedBox(width: leftWidth, child: left),
            if (showRight) ...[
              _AgentResizeHandle(
                onDrag: (dx) {
                  if (span <= 0) return;
                  setState(() {
                    _splitFraction = (_splitFraction + dx / span).clamp(
                      0.2,
                      0.8,
                    );
                  });
                },
              ),
              Expanded(
                child: _splitEditor(split, rightEditor, rightFind, dark),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _splitEditor(
    String split,
    CodeLineEditingController rightEditor,
    CodeFindController rightFind,
    bool dark,
  ) {
    if (_isImageTab(split)) {
      final absolute = _absolutePathFor(split);
      if (absolute == null) {
        return const Center(child: Text('画像を表示できません'));
      }
      return CodingImagePreviewPane(
        absolutePath: absolute,
        cacheEpoch: state.editorBufferEpoch,
      );
    }
    return _editorHost(
      key: const ValueKey('coding-editor-split'),
      path: split,
      editor: rightEditor,
      find: rightFind,
      highlight: CodingSyntax.themeForPath(split, dark: dark),
      dark: dark,
      reveal: false,
      autofocus: false,
      showEditor: identical(_shownRightController, rightEditor),
      minimapCollapsed: _rightMinimapCollapsed,
      onToggleMinimap: () =>
          setState(() => _rightMinimapCollapsed = !_rightMinimapCollapsed),
    );
  }

  Widget _editorHost({
    required Key key,
    required String? path,
    required CodeLineEditingController editor,
    required CodeFindController find,
    required CodeHighlightTheme? highlight,
    required bool dark,
    required bool reveal,
    required bool autofocus,
    required bool showEditor,
    required bool minimapCollapsed,
    required VoidCallback onToggleMinimap,
  }) {
    final novelMode =
        state.index?.kind == CodingWorkspaceKind.novel &&
        path != null &&
        p.extension(path).toLowerCase() == '.txt';
    return _CodeEditorHost(
      key: key,
      controller: editor,
      findController: find,
      highlight: highlight,
      editorFontSize: state.uiFontSizes.editor,
      activeTabPath: path,
      workspaceRoot: state.workspaceRoot,
      workspaceFolders: state.workspaceFolders,
      dartLsp: widget.dartLsp,
      swiftLsp: widget.swiftLsp,
      clangdLsp: widget.clangdLsp,
      minimapCollapsed: minimapCollapsed,
      onToggleMinimap: onToggleMinimap,
      novelSettings: novelMode ? state.novelSettings : null,
      onSave: path == null
          ? onSave
          : () => context.read<CodingAssistBloc>().add(
              CodingAssistSaveTabRequested(path),
            ),
      onAlignIndent: () {
        if (path == null) return;
        onAlignIndent(path, editor);
      },
      onWorkspaceSearch: () => onWorkspaceSearch(editor),
      onWorkspaceSearchFromClick: () => onWorkspaceSearchFromClick(editor),
      onToggleAgent: onToggleAgent,
      revealLine: reveal ? state.revealLine : null,
      revealOffset: reveal ? state.revealOffset : null,
      revealLength: reveal ? state.revealLength : null,
      onRevealConsumed: () => context.read<CodingAssistBloc>().add(
        const CodingAssistRevealLineConsumed(),
      ),
      dark: dark,
      autofocus: autofocus,
      showEditor: showEditor,
      onChanged: (value) {
        if (path == null) return;
        onChanged(path, value);
      },
    );
  }

  Future<void> _insertNovelRuby(BuildContext context) async {
    final path = state.activeTabPath;
    if (path == null) return;
    final editor = controller;
    final selected = editor.selectedText;
    final result = await showDialog<({String base, String ruby})>(
      context: context,
      builder: (ctx) => _NovelRubyInsertDialog(initialBase: selected),
    );
    if (result == null || !context.mounted) return;
    final snippet = CodingNovelRuby.wrap(base: result.base, ruby: result.ruby);
    editor.replaceSelection(snippet);
    onChanged(path, editor.text);
  }

  void _attachOpenFilesToPrompt(
    BuildContext context, {
    required bool activeOnly,
  }) {
    final activePath = state.activeTabPath;
    final files = <CodingAttachedOpenFile>[];
    if (activeOnly) {
      if (activePath == null ||
          _isImageTab(activePath) ||
          _isFlowTab(activePath)) {
        return;
      }
      files.add(
        CodingAttachedOpenFile(
          relativePath: activePath,
          content: controller.text,
        ),
      );
    } else {
      for (final tab in state.openTabs) {
        if (tab.imagePreview || tab.flowDiagram) continue;
        final content = tab.relativePath == activePath
            ? controller.text
            : tab.relativePath == splitPath
            ? (splitController?.text ?? tab.content)
            : tab.content;
        files.add(
          CodingAttachedOpenFile(
            relativePath: tab.relativePath,
            content: content,
          ),
        );
      }
    }
    if (files.isEmpty) return;
    context.read<CodingAssistBloc>().add(CodingAssistOpenFilesAttached(files));
  }
}

class _NovelRubyInsertDialog extends StatefulWidget {
  const _NovelRubyInsertDialog({this.initialBase = ''});

  final String initialBase;

  @override
  State<_NovelRubyInsertDialog> createState() => _NovelRubyInsertDialogState();
}

class _NovelRubyInsertDialogState extends State<_NovelRubyInsertDialog> {
  late final TextEditingController _base;
  late final TextEditingController _ruby;

  @override
  void initState() {
    super.initState();
    _base = TextEditingController(text: widget.initialBase);
    _ruby = TextEditingController();
  }

  @override
  void dispose() {
    _base.dispose();
    _ruby.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(
      context,
    ).pop((base: _base.text.trim(), ruby: _ruby.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ルビを挿入'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _base,
              autofocus: widget.initialBase.isEmpty,
              decoration: const InputDecoration(
                labelText: '漢字（親文字）',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ruby,
              autofocus: widget.initialBase.isNotEmpty,
              decoration: const InputDecoration(
                labelText: 'ルビ（読み）',
                hintText: '例: かんじ',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '挿入形式: |漢字《かんじ》（小説家になろう記法）',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).hintColor,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(onPressed: _submit, child: const Text('挿入')),
      ],
    );
  }
}

class _CodeEditorHost extends StatefulWidget {
  const _CodeEditorHost({
    super.key,
    required this.controller,
    required this.findController,
    required this.highlight,
    required this.activeTabPath,
    required this.workspaceRoot,
    required this.workspaceFolders,
    required this.dartLsp,
    required this.swiftLsp,
    required this.clangdLsp,
    required this.minimapCollapsed,
    required this.onToggleMinimap,
    required this.onSave,
    required this.onAlignIndent,
    required this.onWorkspaceSearch,
    required this.onWorkspaceSearchFromClick,
    required this.onToggleAgent,
    required this.revealLine,
    required this.revealOffset,
    required this.revealLength,
    required this.onRevealConsumed,
    required this.dark,
    required this.editorFontSize,
    required this.autofocus,
    required this.showEditor,
    required this.onChanged,
    this.novelSettings,
  });

  final CodeLineEditingController controller;
  final CodeFindController findController;
  final CodeHighlightTheme? highlight;
  final String? activeTabPath;
  final String? workspaceRoot;
  final List<CodingWorkspaceFolder> workspaceFolders;
  final CodingDartLspController dartLsp;
  final CodingSwiftLspController swiftLsp;
  final CodingClangdLspController clangdLsp;
  final bool minimapCollapsed;
  final VoidCallback onToggleMinimap;
  final CodingNovelSettings? novelSettings;
  final VoidCallback onSave;
  final VoidCallback onAlignIndent;
  final VoidCallback onWorkspaceSearch;
  final VoidCallback onWorkspaceSearchFromClick;
  final VoidCallback onToggleAgent;
  final int? revealLine;
  final int? revealOffset;
  final int? revealLength;
  final VoidCallback onRevealConsumed;
  final bool dark;
  final double editorFontSize;
  final bool autofocus;
  final bool showEditor;
  final ValueChanged<String> onChanged;

  @override
  State<_CodeEditorHost> createState() => _CodeEditorHostState();
}

class _CodeEditorHostState extends State<_CodeEditorHost> {
  /// エディタ寿命に合わせて所有（ミニマップ連動用）。親から毎ビルド new しない。
  late final CodeScrollController _scrollController;
  CodingDartLspPromptsBuilder? _lspPrompts;
  bool _seenDartReady = false;
  bool _seenSwiftReady = false;
  bool _seenClangReady = false;
  OverlayEntry? _definitionEntry;
  String _definitionTitle = '';
  String _definitionBody = '';
  bool _secondaryPointer = false;

  @override
  void initState() {
    super.initState();
    _scrollController = CodeScrollController();
    _seenDartReady = widget.dartLsp.isReady;
    _seenSwiftReady = widget.swiftLsp.isReady;
    _seenClangReady = widget.clangdLsp.isReady;
    _refreshLspPrompts();
    if (widget.revealLine != null) {
      _scheduleReveal();
    }
  }

  @override
  void didUpdateWidget(covariant _CodeEditorHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final dartReady = widget.dartLsp.isReady;
    final swiftReady = widget.swiftLsp.isReady;
    final clangReady = widget.clangdLsp.isReady;
    if (oldWidget.controller != widget.controller) {
      _scrollSelectionIntoView(widget.controller);
    }
    if (oldWidget.activeTabPath != widget.activeTabPath ||
        oldWidget.workspaceRoot != widget.workspaceRoot ||
        oldWidget.dartLsp != widget.dartLsp ||
        oldWidget.swiftLsp != widget.swiftLsp ||
        oldWidget.clangdLsp != widget.clangdLsp ||
        dartReady != _seenDartReady ||
        swiftReady != _seenSwiftReady ||
        clangReady != _seenClangReady) {
      _seenDartReady = dartReady;
      _seenSwiftReady = swiftReady;
      _seenClangReady = clangReady;
      _refreshLspPrompts();
    } else if (_lspPrompts != null) {
      _lspPrompts!.fullText = widget.controller.text;
    }
    if (widget.revealLine != null &&
        (oldWidget.revealLine != widget.revealLine ||
            oldWidget.revealOffset != widget.revealOffset ||
            oldWidget.revealLength != widget.revealLength ||
            oldWidget.activeTabPath != widget.activeTabPath)) {
      _scheduleReveal();
    }
  }

  /// ⌘. / Ctrl+.: 選択範囲（なければキャレット位置の Widget）を別の Widget で包む。
  Future<void> _wrapWidget() async {
    final path = widget.activeTabPath;
    final messenger = ScaffoldMessenger.maybeOf(context);
    void notify(String message) =>
        messenger?.showSnackBar(SnackBar(content: Text(message)));

    if (path == null || p.extension(path).toLowerCase() != '.dart') {
      notify('Widget のラップは Dart ファイルで使えます');
      return;
    }
    final controller = widget.controller;
    final text = controller.text.replaceAll('\r\n', '\n');
    final lines = text.split('\n');
    if (lines.length != controller.codeLines.length) {
      notify('折りたたみを展開してからラップしてください');
      return;
    }
    int offsetOf(int line, int col) {
      var o = 0;
      for (var i = 0; i < line && i < lines.length; i++) {
        o += lines[i].length + 1;
      }
      return o + col;
    }

    final sel = controller.selection;
    final base = offsetOf(sel.baseIndex, sel.baseOffset);
    final extent = offsetOf(sel.extentIndex, sel.extentOffset);
    final range = sel.isCollapsed
        ? CodingWidgetWrapper.findWidgetAt(text, extent)
        : CodingWidgetWrapper.trimSelection(text, base, extent);
    if (range == null) {
      notify(
        sel.isCollapsed
            ? 'キャレット位置に Widget が見つかりません。ラップする範囲を選択してください'
            : '選択範囲が空です',
      );
      return;
    }

    final spec = await showDialog<CodingWidgetWrapSpec>(
      context: context,
      builder: (_) =>
          _WrapWidgetDialog(preview: text.substring(range.start, range.end)),
    );
    if (spec == null || !mounted) return;
    // ダイアログ表示中に本文が変わっていたら中止（範囲がずれるため）。
    if (controller.text.replaceAll('\r\n', '\n') != text) return;

    int lineOf(int offset) {
      var o = 0;
      for (var i = 0; i < lines.length; i++) {
        final next = o + lines[i].length + 1;
        if (offset < next) return i;
        o = next;
      }
      return lines.length - 1;
    }

    CodeLineSelection selectionOf(int start, int end) {
      final sl = lineOf(start);
      final el = lineOf(end);
      return CodeLineSelection(
        baseIndex: sl,
        baseOffset: start - offsetOf(sl, 0),
        extentIndex: el,
        extentOffset: end - offsetOf(el, 0),
      );
    }

    final indentSize = context.read<CodingAssistBloc>().state.indentSize;
    final wrapped = CodingWidgetWrapper.wrap(
      source: text.substring(range.start, range.end),
      spec: spec,
      baseIndent: CodingWidgetWrapper.lineIndentAt(text, range.start),
      unit: ' ' * (indentSize == 2 ? 2 : 4),
    );
    controller.replaceSelection(wrapped, selectionOf(range.start, range.end));
    widget.onChanged(controller.text);
  }

  void _applyNovelNewLine(CodingNovelSettings settings) {
    // 変換中は _NovelNewLineAction.consumesKey が false になり IME へ渡るが、
    // 万一 invoke された場合も改行しない。
    if (widget.controller.isComposing) return;
    final indent = CodingNovelFormatter.newlineIndent(settings);
    widget.controller.replaceSelection('\n$indent');
    widget.onChanged(widget.controller.text);
  }

  void _scrollSelectionIntoView(CodeLineEditingController next) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(widget.controller, next)) return;
      if (!widget.showEditor) {
        _scrollSelectionIntoView(next);
        return;
      }
      final selection = next.selection;
      _scrollController.makeVisible(
        CodeLinePosition(
          index: selection.extentIndex,
          offset: selection.extentOffset,
        ),
      );
    });
  }

  void _scheduleReveal() {
    final reveal = widget.revealLine;
    if (reveal == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.revealLine != reveal) return;
      if (!widget.showEditor) {
        _scheduleReveal();
        return;
      }
      final lineCount = widget.controller.codeLines.length;
      if (lineCount <= 0) {
        widget.onRevealConsumed();
        return;
      }
      final index = (reveal - 1).clamp(0, lineCount - 1);
      final lineText = widget.controller.codeLines[index].text;
      final offset = (widget.revealOffset ?? 0).clamp(0, lineText.length);
      final length = widget.revealLength ?? 0;
      final end = length > 0
          ? (offset + length).clamp(offset, lineText.length)
          : offset;
      try {
        if (end > offset) {
          widget.controller.selection = CodeLineSelection(
            baseIndex: index,
            baseOffset: offset,
            extentIndex: index,
            extentOffset: end,
          );
        } else {
          widget.controller.selection = CodeLineSelection.collapsed(
            index: index,
            offset: offset,
          );
        }
        final pos = CodeLinePosition(index: index, offset: offset);
        _scrollController.makeCenterIfInvisible(pos);
      } catch (_) {}
      widget.onRevealConsumed();
    });
  }

  void _refreshLspPrompts() {
    _lspPrompts?.cancel();
    final path = widget.activeTabPath;
    final root = widget.workspaceRoot;
    if (path == null || root == null) {
      _lspPrompts = null;
      return;
    }
    final lower = path.toLowerCase();
    final CodingLspCompletionSource? source;
    final String suffix;
    if (lower.endsWith('.dart') && widget.dartLsp.isReady) {
      source = widget.dartLsp;
      suffix = '.dart';
    } else if (lower.endsWith('.swift') && widget.swiftLsp.isReady) {
      source = widget.swiftLsp;
      suffix = '.swift';
    } else if (CodingPlatformio.languageIdForPath(path) != null &&
        widget.clangdLsp.isReady) {
      source = widget.clangdLsp;
      suffix = '.cpp';
    } else {
      _lspPrompts = null;
      return;
    }
    final cFamily = CodingPlatformio.languageIdForPath(path) != null;
    _lspPrompts = CodingDartLspPromptsBuilder(
      lsp: source,
      absolutePath:
          CodingWorkspaceSession.absolutePath(
            folders: widget.workspaceFolders,
            fallbackRoot: root,
            workspacePath: path,
          ) ??
          p.join(root, path),
      pathSuffix: suffix,
      acceptsPath: cFamily
          ? (absolute) => CodingPlatformio.languageIdForPath(absolute) != null
          : null,
      fullText: widget.controller.text,
      onNotifierReady: (_) {},
      editingValue: () => widget.controller.value,
    );
  }

  CodingDartDefinitionQuery? _selectedIdentifier() {
    final selection = widget.controller.selection;
    final lines = widget.controller.codeLines;
    if (selection.baseIndex < 0 || selection.baseIndex >= lines.length) {
      return null;
    }
    return codingDartSelectedIdentifier(
      collapsed: selection.isCollapsed,
      baseLine: selection.baseIndex,
      baseOffset: selection.baseOffset,
      extentLine: selection.extentIndex,
      extentOffset: selection.extentOffset,
      lineText: lines[selection.baseIndex].text,
    );
  }

  Future<void> _showEditorContextMenu(Offset globalPosition) async {
    if (!mounted) return;
    final path = widget.activeTabPath;
    final selection = widget.controller.selection;
    final selectedText = widget.controller.selectedText;
    final canAttach =
        path != null &&
        !context.read<CodingAssistBloc>().state.isGenerating &&
        !selection.isCollapsed &&
        selectedText.isNotEmpty;
    final query = _selectedIdentifier();
    final lowerPath = path?.toLowerCase() ?? '';
    final canDefine =
        query != null &&
        (lowerPath.endsWith('.dart') || lowerPath.endsWith('.swift'));
    final canEmphasize =
        widget.novelSettings != null &&
        !selection.isCollapsed &&
        selectedText.trim().isNotEmpty;
    if (!canAttach && !canDefine && !canEmphasize) return;
    final startLine = selection.startIndex + 1;
    final endLine = selection.endIndex + 1;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: [
        if (canAttach)
          PopupMenuItem(
            value: 'attach',
            child: Text(CodingPromptAction.attachSelection.menuLabel),
          ),
        if (canDefine)
          const PopupMenuItem(value: 'definition', child: Text('定義を表示')),
        if (canEmphasize)
          const PopupMenuItem(value: 'emphasis', child: Text('強調ルビを付与')),
      ],
    );
    if (!mounted || selected == null) return;
    if (selected == 'emphasis' && canEmphasize) {
      widget.controller.replaceSelection(
        CodingNovelRuby.emphasize(selectedText),
      );
      widget.onChanged(widget.controller.text);
      return;
    }
    if (selected == 'attach' && path != null && canAttach) {
      context.read<CodingAssistBloc>().add(
        CodingAssistSelectionAttached(
          CodingAttachedSelection(
            relativePath: path,
            startLine: startLine,
            endLine: endLine,
            selectedText: selectedText,
          ),
        ),
      );
      return;
    }
    if (selected == 'definition' && query != null) {
      await _showDefinitionBalloon(globalPosition, query);
    }
  }

  Future<void> _showDefinitionBalloon(
    Offset anchor,
    CodingDartDefinitionQuery query,
  ) async {
    final path = widget.activeTabPath;
    final root = widget.workspaceRoot;
    final lower = path?.toLowerCase() ?? '';
    final isDart = lower.endsWith('.dart');
    final isSwift = lower.endsWith('.swift');
    final ready =
        path != null &&
        root != null &&
        ((isDart && widget.dartLsp.isReady) ||
            (isSwift && widget.swiftLsp.isReady));
    _presentDefinitionBalloon(anchor, query.word, '取得中…');
    if (!ready) {
      _presentDefinitionBalloon(anchor, query.word, '定義が見つかりません');
      return;
    }
    final absolutePath =
        CodingWorkspaceSession.absolutePath(
          folders: widget.workspaceFolders,
          fallbackRoot: root,
          workspacePath: path,
        ) ??
        p.join(root, path);
    final snippet = isSwift
        ? await widget.swiftLsp.definitionAt(
            absolutePath: absolutePath,
            content: widget.controller.text,
            line: query.line,
            character: query.character,
          )
        : await widget.dartLsp.definitionAt(
            absolutePath: absolutePath,
            content: widget.controller.text,
            line: query.line,
            character: query.character,
          );
    if (!mounted || _definitionEntry == null) return;
    if (snippet == null) {
      _presentDefinitionBalloon(anchor, query.word, '定義が見つかりません');
      return;
    }
    _presentDefinitionBalloon(anchor, snippet.title, snippet.body);
  }

  void _presentDefinitionBalloon(Offset anchor, String title, String body) {
    _definitionTitle = title;
    _definitionBody = body;
    final existing = _definitionEntry;
    if (existing != null) {
      existing.markNeedsBuild();
      return;
    }
    final entry = OverlayEntry(
      builder: (context) {
        return CodingDartDefinitionBalloon(
          anchor: anchor,
          title: _definitionTitle,
          body: _definitionBody,
          onDismiss: _dismissDefinitionBalloon,
        );
      },
    );
    _definitionEntry = entry;
    Overlay.of(context).insert(entry);
  }

  void _dismissDefinitionBalloon() {
    _definitionEntry?.remove();
    _definitionEntry = null;
  }

  @override
  void dispose() {
    _lspPrompts?.cancel();
    _dismissDefinitionBalloon();
    _scrollController.verticalScroller.dispose();
    _scrollController.horizontalScroller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 入力のたびに全文を LSP 橋渡しへ渡す
    _lspPrompts?.fullText = widget.controller.text;

    final editor = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind != PointerDeviceKind.mouse) return;
        if (event.buttons == kSecondaryButton) {
          _secondaryPointer = true;
          _dismissDefinitionBalloon();
          return;
        }
        _secondaryPointer = false;
        if (event.buttons != kPrimaryButton) return;
        final keys = HardwareKeyboard.instance.logicalKeysPressed;
        final mod =
            keys.contains(LogicalKeyboardKey.metaLeft) ||
            keys.contains(LogicalKeyboardKey.metaRight) ||
            keys.contains(LogicalKeyboardKey.controlLeft) ||
            keys.contains(LogicalKeyboardKey.controlRight);
        if (!mod) return;
        // キャレット移動後に選択／識別子／記号列を拾う
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          widget.onWorkspaceSearchFromClick();
        });
      },
      onPointerUp: (event) {
        if (!_secondaryPointer) return;
        _secondaryPointer = false;
        if (event.kind != PointerDeviceKind.mouse) return;
        _showEditorContextMenu(event.position);
      },
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.keyL, meta: true, alt: true):
              _AlignIndentIntent(),
          SingleActivator(LogicalKeyboardKey.keyL, control: true, alt: true):
              _AlignIndentIntent(),
          SingleActivator(LogicalKeyboardKey.period, meta: true):
              _WrapWidgetIntent(),
          SingleActivator(LogicalKeyboardKey.period, control: true):
              _WrapWidgetIntent(),
          SingleActivator(LogicalKeyboardKey.keyF, meta: true, shift: true):
              _WorkspaceSearchIntent(),
          SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true):
              _WorkspaceSearchIntent(),
          SingleActivator(LogicalKeyboardKey.keyW, meta: true):
              _CloseEditorTabIntent(),
          SingleActivator(LogicalKeyboardKey.keyW, control: true):
              _CloseEditorTabIntent(),
          SingleActivator(LogicalKeyboardKey.keyB, meta: true, shift: true):
              _ToggleAgentIntent(),
          SingleActivator(LogicalKeyboardKey.keyB, control: true, shift: true):
              _ToggleAgentIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _AlignIndentIntent: CallbackAction<_AlignIndentIntent>(
              onInvoke: (_) {
                widget.onAlignIndent();
                return null;
              },
            ),
            _WrapWidgetIntent: CallbackAction<_WrapWidgetIntent>(
              onInvoke: (_) {
                _wrapWidget();
                return null;
              },
            ),
            _WorkspaceSearchIntent: CallbackAction<_WorkspaceSearchIntent>(
              onInvoke: (_) {
                widget.onWorkspaceSearch();
                return null;
              },
            ),
            _CloseEditorTabIntent: CallbackAction<_CloseEditorTabIntent>(
              onInvoke: (_) {
                final path = widget.activeTabPath;
                if (path == null) return null;
                context.read<CodingAssistBloc>().add(
                  CodingAssistCloseTabRequested(path),
                );
                return null;
              },
            ),
            _ToggleAgentIntent: CallbackAction<_ToggleAgentIntent>(
              onInvoke: (_) {
                widget.onToggleAgent();
                return null;
              },
            ),
          },
          child: widget.showEditor
              ? CodeEditor(
                  // コントローラを差し替えると re_editor が前の Undo 用リスナーを外さない。
                  // タブ（コントローラ）が変わるたびにエディタ状態を作り直す。
                  key: ValueKey<CodeLineEditingController>(widget.controller),
                  controller: widget.controller,
                  findController: widget.findController,
                  scrollController: _scrollController,
                  findBuilder: (context, findController, readOnly) =>
                      CodingFindPanel(
                        controller: findController,
                        readOnly: readOnly,
                      ),
                  // ⌘/ または Ctrl+/ は re_editor 既定。ブロックコメントは無効化（§2.2.3）。
                  shortcutsActivatorsBuilder:
                      const CodingAssistShortcutsActivatorsBuilder(),
                  // 括弧自動閉じは日本語 IME 変換中に選択／挿入がずれやすいのでオフ。
                  autocompleteSymbols: false,
                  commentFormatter: CodingSyntax.commentFormatterForPath(
                    widget.activeTabPath,
                  ),
                  wordWrap: widget.novelSettings != null,
                  autofocus: widget.autofocus,
                  padding: const EdgeInsets.all(8),
                  // re_editor は Cmd/Ctrl+S を CodeShortcutSaveIntent で消費するが
                  // 既定ハンドラが無いため、ここで保存を接続する。
                  shortcutOverrideActions: {
                    CodeShortcutSaveIntent:
                        CallbackAction<CodeShortcutSaveIntent>(
                          onInvoke: (_) {
                            widget.onSave();
                            return null;
                          },
                        ),
                    if (widget.novelSettings != null)
                      CodeShortcutNewLineIntent: _NovelNewLineAction(
                        controller: widget.controller,
                        onInvoke: (_) {
                          _applyNovelNewLine(widget.novelSettings!);
                          return null;
                        },
                      ),
                  },
                  style: CodeEditorStyle(
                    fontSize: widget.editorFontSize,
                    fontFamily: widget.novelSettings != null
                        ? null
                        : 'monospace',
                    backgroundColor: AppColors.of(context).editorBackground,
                    codeTheme: widget.highlight,
                  ),
                  indicatorBuilder:
                      (context, editingController, chunkController, notifier) {
                        final gutterBg = AppColors.of(
                          context,
                        ).editorGutterBackground;
                        return ColoredBox(
                          color: gutterBg,
                          child: Row(
                            children: [
                              DefaultCodeLineNumber(
                                controller: editingController,
                                notifier: notifier,
                              ),
                              DefaultCodeChunkIndicator(
                                width: 16,
                                controller: chunkController,
                                notifier: notifier,
                              ),
                            ],
                          ),
                        );
                      },
                  onChanged: (_) => widget.onChanged(widget.controller.text),
                )
              : const SizedBox.expand(),
        ),
      ),
    );

    // Dart 補完の有無で CodeAutocomplete を付け外しすると、同じフレームで
    // CodeEditor が破棄され作り直される。共有コントローラの通知が、まだ
    // dispose 前の入力接続から inactive な Element へ findRenderObject して
    // ⌘W（タブを閉じた直後）に落ちることがある。親は常に同じにする。
    final promptsBuilder = _lspPrompts;
    final editorChild = CodeAutocomplete(
      viewBuilder: (context, notifier, onSelected) {
        final active = _lspPrompts;
        if (active == null) return const _InactiveAutocompleteView();
        return CodingDartCompletionListView(
          notifier: notifier,
          onSelected: onSelected,
          promptsBuilder: active,
        );
      },
      promptsBuilder: promptsBuilder ?? const _InactiveAutocompletePrompts(),
      child: editor,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: editorChild),
        CodingMinimap(
          editingController: widget.controller,
          scrollController: _scrollController,
          collapsed: widget.minimapCollapsed,
          onToggleCollapsed: widget.onToggleMinimap,
          backgroundColor: AppColors.of(context).minimapBackground,
        ),
      ],
    );
  }
}

class _InactiveAutocompleteView extends StatelessWidget
    implements PreferredSizeWidget {
  const _InactiveAutocompleteView();

  @override
  Size get preferredSize => Size.zero;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _InactiveAutocompletePrompts implements CodeAutocompletePromptsBuilder {
  const _InactiveAutocompletePrompts();

  @override
  CodeAutocompleteEditingValue? build(
    BuildContext context,
    CodeLine codeLine,
    CodeLineSelection selection,
  ) {
    return null;
  }
}

/// 小説モードの改行字下げ。re_editor 既定の `_CompoDoNothingCallbackAction` と同様、
/// IME 変換中は Enter を消費せずプラットフォーム（IME 確定）へ渡す。
class _NovelNewLineAction extends CallbackAction<CodeShortcutNewLineIntent> {
  _NovelNewLineAction({required this.controller, required super.onInvoke});

  final CodeLineEditingController controller;

  @override
  bool consumesKey(CodeShortcutNewLineIntent intent) => !controller.isComposing;
}

/// 仮適用中の変更をエディタ上で Keep／Undo するバー。
class _StagedPatchReviewBanner extends StatelessWidget {
  const _StagedPatchReviewBanner({required this.patch});

  final CodingProposedPatch patch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final before = patch.stagedBeforeContent;
    final after = patch.stagedAfterContent;
    final hunkCount = before != null && after != null
        ? CodingInlineDiff.hunks(
            beforeContent: before,
            afterContent: after,
          ).length
        : 0;
    final range =
        patch.stagedHighlightStart != null && patch.stagedHighlightEnd != null
        ? '（${patch.stagedHighlightStart}-${patch.stagedHighlightEnd} 行）'
        : '';
    final multi = hunkCount > 1;
    return Material(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            Icon(
              Icons.rate_review_outlined,
              size: 18,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                multi
                    ? 'エディタ内に新旧差分を表示中（変更 $hunkCount 箇所）。箇所ごとに Keep／Undo、または一括で操作'
                    : 'エディタ内に新旧差分を表示中$range。Keep で確定、Undo で戻す',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
            FilledButton(
              onPressed: () => context.read<CodingAssistBloc>().add(
                CodingAssistKeepStagedPatchRequested(patch.id),
              ),
              child: Text(multi ? 'すべて Keep' : 'Keep'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => context.read<CodingAssistBloc>().add(
                CodingAssistUndoStagedPatchRequested(patch.id),
              ),
              child: Text(multi ? 'すべて Undo' : 'Undo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 変更塊（hunk）ごとの小さな Keep／Undo ボタン。エディタ差分とカードで共用。
class _StagedHunkActions extends StatelessWidget {
  const _StagedHunkActions({required this.patchId, required this.hunkIndex});

  final String patchId;
  final int hunkIndex;

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 20),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          style: style,
          onPressed: () => context.read<CodingAssistBloc>().add(
            CodingAssistKeepStagedHunkRequested(patchId, hunkIndex),
          ),
          child: const Text('Keep'),
        ),
        TextButton(
          style: style.copyWith(
            foregroundColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.error,
            ),
          ),
          onPressed: () => context.read<CodingAssistBloc>().add(
            CodingAssistUndoStagedHunkRequested(patchId, hunkIndex),
          ),
          child: const Text('Undo'),
        ),
      ],
    );
  }
}

String _hunkLineLabel(CodingInlineDiffHunk h) {
  if (h.insertedLines.isEmpty) return '${h.beforeStart}-${h.beforeEnd} 行を削除';
  if (h.afterStart == h.afterEnd) return '${h.afterStart} 行目';
  return '${h.afterStart}-${h.afterEnd} 行目';
}

/// 差分表示の1行分。変更塊の先頭には Keep／Undo の見出し行が入る。
class _InlineDiffRow {
  const _InlineDiffRow.line(this.line) : hunk = null;
  const _InlineDiffRow.header(this.hunk) : line = null;

  final CodingInlineDiffLine? line;
  final CodingInlineDiffHunk? hunk;
}

/// staged 中は CodeEditor の代わりに赤／緑の行差分を見せる。
class _StagedInlineDiffView extends StatefulWidget {
  const _StagedInlineDiffView({
    super.key,
    required this.patch,
    required this.fontSize,
  });

  final CodingProposedPatch patch;
  final double fontSize;

  @override
  State<_StagedInlineDiffView> createState() => _StagedInlineDiffViewState();
}

class _StagedInlineDiffViewState extends State<_StagedInlineDiffView> {
  static const double _rowExtent = 22;

  final _scroll = ScrollController();
  List<_InlineDiffRow> _rows = const [];
  int _hunkCount = 0;
  int? _firstChange;

  @override
  void initState() {
    super.initState();
    _rebuild();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToChange());
  }

  @override
  void didUpdateWidget(covariant _StagedInlineDiffView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patch.id != widget.patch.id ||
        oldWidget.patch.stagedBeforeContent !=
            widget.patch.stagedBeforeContent ||
        oldWidget.patch.stagedAfterContent != widget.patch.stagedAfterContent) {
      final sameFile = oldWidget.patch.id == widget.patch.id;
      _rebuild();
      // hunk を1つ解決した直後はスクロール位置を保つ
      if (!sameFile) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToChange());
      }
    }
  }

  void _rebuild() {
    final full = CodingInlineDiff.linesFromBeforeAfter(
      beforeContent: widget.patch.stagedBeforeContent ?? '',
      afterContent: widget.patch.stagedAfterContent ?? '',
    );
    final hunks = CodingInlineDiff.hunksFromLines(full);
    _hunkCount = hunks.length;
    // 一致行を畳み、削除／追加が画面先頭付近で必ず見えるようにする。
    final collapsed = CodingInlineDiff.collapseUnchanged(full, contextLines: 3);
    final rows = <_InlineDiffRow>[];
    int? lastHunk;
    for (final line in collapsed) {
      final h = line.hunkIndex;
      if (h != null && h != lastHunk) {
        rows.add(_InlineDiffRow.header(hunks[h]));
      }
      lastHunk = h;
      rows.add(_InlineDiffRow.line(line));
    }
    _rows = rows;
    _firstChange = rows.indexWhere((r) => r.hunk != null);
    if (_firstChange == -1) _firstChange = null;
  }

  void _jumpToChange() {
    final index = _firstChange;
    if (index == null || !_scroll.hasClients) return;
    final target = (index * _rowExtent) - 80;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final gutterW = _gutterWidth(_rows.length);
    return ColoredBox(
      color: colors.editorBackground,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemExtent: _rowExtent,
        itemCount: _rows.length,
        itemBuilder: (context, index) {
          final row = _rows[index];
          final hunk = row.hunk;
          if (hunk != null) {
            return _buildHunkHeader(context, hunk, colors);
          }
          return _buildLine(row.line!, colors, gutterW);
        },
      ),
    );
  }

  Widget _buildHunkHeader(
    BuildContext context,
    CodingInlineDiffHunk hunk,
    AppColors colors,
  ) {
    return ColoredBox(
      color: colors.editorGutterBackground,
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '変更 ${hunk.index + 1}／$_hunkCount（${_hunkLineLabel(hunk)}）',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.fontSize - 1,
                color: colors.contentMuted,
              ),
            ),
          ),
          _StagedHunkActions(patchId: widget.patch.id, hunkIndex: hunk.index),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildLine(
    CodingInlineDiffLine line,
    AppColors colors,
    double gutterW,
  ) {
    final Color? bg;
    final Color fg;
    final String mark;
    final decoration = line.op == CodingInlineDiffOp.delete
        ? TextDecoration.lineThrough
        : null;
    switch (line.op) {
      case CodingInlineDiffOp.delete:
        bg = colors.diffRemoveBackground;
        fg = colors.diffRemoveForeground;
        mark = '-';
      case CodingInlineDiffOp.insert:
        bg = colors.diffAddBackground;
        fg = colors.diffAddForeground;
        mark = '+';
      case CodingInlineDiffOp.equal:
        bg = null;
        fg = colors.contentForeground;
        mark = ' ';
    }
    final lineNo = switch (line.op) {
      CodingInlineDiffOp.delete => line.beforeLine,
      CodingInlineDiffOp.insert => line.afterLine,
      CodingInlineDiffOp.equal => line.afterLine ?? line.beforeLine,
    };
    return ColoredBox(
      color: bg ?? colors.editorBackground,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: gutterW,
            child: ColoredBox(
              color: colors.editorGutterBackground,
              child: Text(
                lineNo?.toString() ?? '',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: widget.fontSize - 1,
                  height: 1.2,
                  color: colors.contentMuted,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 18,
            child: Text(
              mark,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: widget.fontSize,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
          Expanded(
            child: Text(
              line.text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: widget.fontSize,
                height: 1.2,
                color: fg,
                decoration: decoration,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static double _gutterWidth(int lineCount) {
    final digits = lineCount <= 0 ? 1 : '$lineCount'.length;
    return (digits * 8.0 + 16).clamp(28.0, 56.0);
  }
}
