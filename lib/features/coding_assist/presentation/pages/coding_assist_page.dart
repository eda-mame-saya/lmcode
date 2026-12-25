import 'dart:io' as io;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:re_editor/re_editor.dart';

import '../../../../injection.dart';
import '../../../../routes.dart';
import '../../../../theme.dart';
import '../widget/coding_markdown.dart';
import '../../../api_settings/data/datasources/custom_llm_models_local_datasource.dart';
import '../../../api_settings/domain/entities/coding_llm_backend.dart';
import '../../../api_settings/domain/entities/custom_llm_model.dart';
import '../../../api_settings/domain/entities/local_llm_connection_settings.dart';
import '../../../api_settings/domain/entities/strata_thinking_effort.dart';
import '../../../generative_ai/domain/gemma_mtp_draft.dart';
import '../../../generative_ai/domain/mmproj_companion.dart';
import '../../../api_settings/domain/usecases/get_connection_settings.dart';
import '../../../oss_licenses/presentation/open_oss_licenses_page.dart';
import '../../../../core/theme/app_color_tokens.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../../../core/theme/app_theme_presets.dart';
import '../../../../core/widgets/app_color_picker_dialog.dart';
import '../../../../core/widgets/brand_confirm_dialog.dart';
import '../../domain/coding_agent_map.dart';
import '../../domain/coding_auto_sleep.dart';
import '../../domain/coding_debug_exchange.dart';
import '../../domain/coding_harness_settings.dart';
import '../../domain/coding_agent_flow.dart';
import '../../domain/coding_image_prompt.dart';
import '../../domain/coding_agent_progress.dart';
import '../../domain/coding_pattern.dart';
import '../../data/coding_pio_resolver.dart';
import '../../domain/coding_platformio.dart';
import '../../domain/coding_retrieve_policy.dart';
import '../../domain/coding_screen_design_card.dart';
import '../../domain/coding_dart_definition.dart';
import '../../domain/coding_editor_file_kind.dart';
import '../../domain/coding_editor_file_link.dart';
import '../../domain/coding_editor_split.dart';
import '../../domain/coding_file_tree.dart';
import '../../domain/coding_flow_file.dart';
import '../../domain/coding_folder_expansion.dart';
import '../../domain/coding_user_history_view.dart';
import '../../domain/coding_git.dart';
import '../../domain/coding_indent_aligner.dart';
import '../../domain/coding_novel_formatter.dart';
import '../../domain/coding_novel_keywords.dart';
import '../../domain/coding_novel_ruby.dart';
import '../../domain/coding_novel_settings.dart';
import '../../domain/coding_inline_diff.dart';
import '../../domain/coding_patch.dart';
import '../../domain/coding_prompt_action.dart';
import '../../domain/coding_task_evaluation.dart';
import '../../domain/coding_terminal_shell.dart';
import '../../domain/coding_ui_font_sizes.dart';
import '../../domain/coding_unsaved_editor.dart';
import '../../domain/coding_widget_wrapper.dart';
import '../../domain/coding_workspace_kind.dart';
import '../../domain/coding_workspace_session.dart';
import '../../domain/coding_workspace_search.dart';
import '../../domain/entities/coding_assist_entities.dart';
import '../bloc/coding_assist_bloc.dart';
import '../coding_symbol_gateway.dart';
import '../coding_tab_editors.dart';
import '../prompt/coding_assist_prompts.dart';
import '../widget/coding_clangd_lsp.dart';
import '../widget/coding_dart_completion.dart';
import '../widget/coding_swift_lsp.dart';
import '../widget/coding_dart_definition_balloon.dart';
import '../widget/coding_find_panel.dart';
import '../widget/coding_image_preview.dart';
import '../widget/coding_markup_preview.dart';
import '../widget/coding_minimap.dart';
import '../widget/coding_ram_usage_indicator.dart';
import '../widget/coding_shortcuts.dart';
import '../widget/coding_syntax.dart';
import '../widget/coding_flutter_create_dialog.dart';
import '../widget/coding_terminal_panel.dart';
import '../widget/coding_user_prompt_preview.dart';
import '../widget/flow/coding_flow_editor_pane.dart';
import '../widget/flow/coding_flow_session_store.dart';

part '../widget/coding_assist_agent_flow_dialog.dart';
part '../widget/coding_assist_chat_pane.dart';
part '../widget/coding_assist_dialogs.dart';
part '../widget/coding_assist_settings_dialog.dart';
part '../widget/coding_assist_editor_pane.dart';
part '../widget/coding_assist_file_tree.dart';
part '../widget/coding_assist_patch_card.dart';
part '../widget/coding_assist_prompt_actions.dart';
part '../widget/coding_assist_screen_design_card.dart';
part '../widget/coding_assist_status_bar.dart';
part '../widget/coding_assist_toolbar.dart';
part '../widget/coding_novel_keywords_pane.dart';

class _AlignIndentIntent extends Intent {
  const _AlignIndentIntent();
}

class _WrapWidgetIntent extends Intent {
  const _WrapWidgetIntent();
}

class _WorkspaceSearchIntent extends Intent {
  const _WorkspaceSearchIntent();
}

class _CloseEditorTabIntent extends Intent {
  const _CloseEditorTabIntent();
}

class _ToggleAgentIntent extends Intent {
  const _ToggleAgentIntent();
}

bool _sameEditorTabPaths(List<CodingOpenTab> a, List<CodingOpenTab> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].relativePath != b[i].relativePath ||
        a[i].imagePreview != b[i].imagePreview ||
        a[i].flowDiagram != b[i].flowDiagram) {
      return false;
    }
  }
  return true;
}

/// エディタ選択、なければキャレット位置の識別子または記号列を検索語にする。
String? codingAssistEditorSearchQuery(CodeLineEditingController controller) {
  if (!controller.selection.isCollapsed) {
    final selected = controller.selectedText.trim();
    if (selected.isEmpty) return null;
    // 複数行選択は先頭行だけ（フォルダ検索は1語想定）
    final firstLine = selected.split('\n').first.trim();
    return firstLine.isEmpty ? null : firstLine;
  }
  final index = controller.selection.baseIndex;
  if (index < 0 || index >= controller.codeLines.length) return null;
  final line = controller.codeLines[index].text;
  final offset = controller.selection.baseOffset.clamp(0, line.length);
  return _searchTokenAt(line, offset);
}

/// 検索語が空白以外の記号を含むか（識別子だけなら false）。
bool codingAssistSearchQueryHasSymbol(String query) {
  for (final c in query.codeUnits) {
    if (!_isSearchIdent(c) && !_isSearchSpace(c)) return true;
  }
  return false;
}

/// キャレット位置の識別子、または連続する記号（`=>` `.` `?.` など）。
///
/// 空白で区切る。識別子の途中では記号まで伸ばさない。
/// 記号の上では直前の識別子へ戻さず、その記号列を返す。
String? _searchTokenAt(String line, int offset) {
  if (line.isEmpty) return null;
  var i = offset;
  var kind = _searchCharKind(line, i);
  if (kind == _SearchCharKind.other) {
    kind = _searchCharKind(line, i - 1);
    if (kind == _SearchCharKind.other) return null;
    i--;
  }
  var start = i;
  while (start > 0 && _searchCharKind(line, start - 1) == kind) {
    start--;
  }
  var end = i + 1;
  while (end < line.length && _searchCharKind(line, end) == kind) {
    end++;
  }
  final word = line.substring(start, end);
  return word.isEmpty ? null : word;
}

enum _SearchCharKind { ident, symbol, other }

_SearchCharKind _searchCharKind(String line, int index) {
  if (index < 0 || index >= line.length) return _SearchCharKind.other;
  final c = line.codeUnitAt(index);
  if (_isSearchIdent(c)) return _SearchCharKind.ident;
  if (_isSearchSpace(c)) return _SearchCharKind.other;
  return _SearchCharKind.symbol;
}

bool _isSearchIdent(int c) =>
    (c >= 0x41 && c <= 0x5a) ||
    (c >= 0x61 && c <= 0x7a) ||
    (c >= 0x30 && c <= 0x39) ||
    c == 0x5f ||
    c == 0x24; // $

bool _isSearchSpace(int c) => String.fromCharCode(c).trim().isEmpty;

class CodingAssistPage extends StatelessWidget {
  const CodingAssistPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          getIt<CodingAssistBloc>()..add(const CodingAssistStarted()),
      child: const _CodingAssistView(),
    );
  }
}

class _CodingAssistView extends StatefulWidget {
  const _CodingAssistView();

  @override
  State<_CodingAssistView> createState() => _CodingAssistViewState();
}

class _CodingAssistViewState extends State<_CodingAssistView> {
  static const _agentWidthMin = 290.0;
  static const _agentWidthMax = 720.0;
  static const _agentWidthDefault = 360.0;
  static const _agentCollapsedWidth = 20.0;
  static const _keywordsWidthMin = 200.0;
  static const _keywordsWidthMax = 420.0;
  static const _keywordsWidthDefault = 260.0;
  static const _keywordsCollapsedWidth = 20.0;

  final _draftController = TextEditingController();
  late final CodingTabEditors _tabs = CodingTabEditors(
    onSelectionChanged: _onEditorSelectionChanged,
  );
  CodeLineEditingController get _editorController => _tabs.active;
  CodeFindController get _findController => _tabs.findController;
  final _leftMenuKey = GlobalKey<_LeftMenuPaneState>();
  final _editorPaneKey = GlobalKey<_EditorPaneState>();
  final _dartLsp = CodingDartLspController();
  final _swiftLsp = CodingSwiftLspController();
  final _clangdLsp = CodingClangdLspController();
  String? _clangdRoot;
  late final CodingSymbolGateway _symbolGateway = CodingSymbolGateway(
    dart: _dartLsp,
    swift: _swiftLsp,
  );
  String? _lspDartKey;
  String? _lspSwiftKey;
  List<CustomLlmModel> _customModels = const [];
  bool _applyingEditorText = false;
  bool _agentCollapsed = false;
  bool _keywordsCollapsed = false;
  bool _leftMenuCollapsed = false;
  bool _minimapCollapsed = false;
  double _agentWidth = _agentWidthDefault;
  double _keywordsWidth = _keywordsWidthDefault;
  bool _hasEditorSelection = false;
  int _boundDraftEpoch = 0;
  int _boundEditorBufferEpoch = 0;
  bool _allowPop = false;
  bool _leaveCheckOpen = false;
  static const _leftMenuWidth = 280.0;
  static const _leftMenuCollapsedWidth = 20.0;

  @override
  void initState() {
    super.initState();
    _loadCustomModels();
    _dartLsp.addListener(_onDartLspChanged);
    _swiftLsp.addListener(_onDartLspChanged);
    _clangdLsp.addListener(_onDartLspChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.read<CodingAssistBloc>().symbolIndex = _symbolGateway;
  }

  void _rebindEditorIndent(int indentSize) {
    _tabs.rebindIndent(indentSize);
  }

  void _replaceEditorText(CodeLineEditingController controller, String text) {
    final previous = controller.selection.extent;
    _applyingEditorText = true;
    // re_editor の text 代入は選択を (0,0) に戻すので、元のキャレットへ戻す。
    controller.text = text;
    final lines = controller.codeLines;
    final index = previous.index.clamp(0, lines.length - 1);
    final offset = previous.offset.clamp(0, lines[index].length);
    controller.selection = CodeLineSelection.collapsed(
      index: index,
      offset: offset,
    );
    _applyingEditorText = false;
  }

  void _retireEditorsAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tabs.disposeRetired();
    });
  }

  void _alignIndent() {
    final state = context.read<CodingAssistBloc>().state;
    final path = state.activeTabPath;
    if (path == null) return;
    final tab = state.openTabs
        .where((item) => item.relativePath == path)
        .firstOrNull;
    if (tab?.imagePreview == true || tab?.flowDiagram == true) return;
    _alignIndentOf(path, _editorController);
  }

  void _alignIndentOf(String path, CodeLineEditingController controller) {
    final state = context.read<CodingAssistBloc>().state;
    final sel = controller.selection;
    final text = controller.text;
    final novelTxt =
        state.index?.kind == CodingWorkspaceKind.novel &&
        p.extension(path).toLowerCase() == '.txt';
    final String next;
    if (novelTxt) {
      next = sel.isCollapsed
          ? CodingNovelFormatter.format(text, settings: state.novelSettings)
          : CodingNovelFormatter.format(
              text,
              settings: state.novelSettings,
              startLineIndex: sel.startIndex,
              endLineIndex: sel.endIndex,
            );
    } else {
      next = sel.isCollapsed
          ? CodingIndentAligner.align(
              text,
              indentSize: state.indentSize,
              relativePath: path,
            )
          : CodingIndentAligner.align(
              text,
              indentSize: state.indentSize,
              relativePath: path,
              startLineIndex: sel.startIndex,
              endLineIndex: sel.endIndex,
            );
    }
    if (next == text) return;
    _applyingEditorText = true;
    controller.text = next;
    _applyingEditorText = false;
    context.read<CodingAssistBloc>().add(
      CodingAssistTabContentChanged(relativePath: path, content: next),
    );
  }

  void _onDartLspChanged() {
    if (mounted) setState(() {});
  }

  String _languageServerKey(CodingAssistState state) {
    final kind = state.index?.kind;
    final folders = state.workspaceFolders;
    if (kind == CodingWorkspaceKind.flutter) {
      final roots = folders.isEmpty
          ? [if ((state.workspaceRoot ?? '').isNotEmpty) state.workspaceRoot!]
          : [
              for (final folder in folders)
                if (folder.kind == CodingWorkspaceKind.flutter) folder.rootPath,
            ];
      return 'dart:${roots.join('\n')}';
    }
    if (kind == CodingWorkspaceKind.swiftXcode) {
      return 'swift:${state.workspaceRoot ?? ''}';
    }
    if (kind == CodingWorkspaceKind.platformio) {
      return 'clang:${state.workspaceRoot ?? ''}';
    }
    return '';
  }

  Future<void> _syncDartLsp(CodingAssistState state) async {
    _symbolGateway.resolveAbsolute = (workspacePath) =>
        CodingWorkspaceSession.absolutePath(
          folders: state.workspaceFolders,
          fallbackRoot: state.workspaceRoot,
          workspacePath: workspacePath,
        );
    final root = state.workspaceRoot?.trim();
    final key = root == null || root.isEmpty ? '' : _languageServerKey(state);
    final dartKey = key.startsWith('dart:') ? key : '';
    final swiftKey = key.startsWith('swift:') ? key : '';
    if (_lspDartKey == dartKey && _lspSwiftKey == swiftKey) {
      await _syncClangd(state);
      return;
    }
    final previousDart = _lspDartKey;
    final previousSwift = _lspSwiftKey;
    _lspDartKey = dartKey;
    _lspSwiftKey = swiftKey;
    if (dartKey.isEmpty) {
      if (previousDart != null && previousDart.isNotEmpty) {
        await _dartLsp.detach();
      }
    } else if (previousDart != dartKey) {
      final settings = await getIt<GetConnectionSettings>()();
      if (!mounted) return;
      final list = dartKey
          .substring(5)
          .split('\n')
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isEmpty) {
        await _dartLsp.detach();
      } else {
        await _dartLsp.attachWorkspace(
          workspaceRoot: list.first,
          analysisRoots: list,
          dartSdkPathSetting: settings.dartSdkPath,
        );
      }
    }
    if (!mounted) return;
    if (swiftKey.isEmpty) {
      if (previousSwift != null && previousSwift.isNotEmpty) {
        await _swiftLsp.detach();
      }
    } else if (previousSwift != swiftKey) {
      await _swiftLsp.attachWorkspace(workspaceRoot: root!);
    }
    if (!mounted) return;
    await _syncClangd(state);
  }

  Future<void> _syncClangd(CodingAssistState state) async {
    final root = state.workspaceRoot?.trim() ?? '';
    final platformio =
        state.index?.kind == CodingWorkspaceKind.platformio && root.isNotEmpty;
    if (!platformio) {
      if (_clangdRoot != null) {
        _clangdRoot = null;
        await _clangdLsp.detach();
      }
      return;
    }
    String? pio;
    try {
      final settings = await getIt<GetConnectionSettings>()();
      if (!mounted) return;
      pio = await CodingPioResolver.resolve(settings.pioPath);
    } catch (_) {
      pio = await CodingPioResolver.resolve(null);
    }
    if (!mounted) return;
    if (_clangdRoot == root &&
        _clangdLsp.attachedRoot == root &&
        _clangdLsp.pioExecutable == pio) {
      return;
    }
    _clangdRoot = root;
    await _clangdLsp.attachWorkspace(workspaceRoot: root, pioExecutable: pio);
  }

  void _onEditorSelectionChanged() {
    final has =
        !_editorController.selection.isCollapsed &&
        _editorController.selectedText.isNotEmpty;
    if (has != _hasEditorSelection) {
      setState(() => _hasEditorSelection = has);
    }
  }

  Future<void> _openEngineSettings(BuildContext context) async {
    await context.push<bool>(AppRoutes.apiKeys);
    if (!mounted) return;
    // S11 でモデル／SDK が変わっている可能性があるので戻ったら再同期する。
    _lspDartKey = null;
    _lspSwiftKey = null;
    _clangdRoot = null;
    await _clangdLsp.detach();
    if (!mounted) return;
    await _loadCustomModels();
    if (!context.mounted) return;
    await _syncClangd(context.read<CodingAssistBloc>().state);
    if (!context.mounted) return;
    context.read<CodingAssistBloc>().add(const CodingAssistStarted());
  }

  Future<void> _openCustomPrompts(BuildContext context) async {
    await context.push<void>(AppRoutes.customPrompts);
  }

  Future<void> _loadCustomModels() async {
    try {
      final list = await getIt<CustomLlmModelsLocalDataSource>().list();
      if (mounted) setState(() => _customModels = list);
    } catch (_) {}
  }

  @override
  void dispose() {
    _dartLsp.removeListener(_onDartLspChanged);
    _dartLsp.dispose();
    _swiftLsp.removeListener(_onDartLspChanged);
    _swiftLsp.dispose();
    _clangdLsp.removeListener(_onDartLspChanged);
    _clangdLsp.dispose();
    _draftController.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _closeActiveTab() {
    final path =
        _editorPaneKey.currentState?.shortcutClosePath ??
        context.read<CodingAssistBloc>().state.activeTabPath;
    if (path == null) return;
    context.read<CodingAssistBloc>().add(CodingAssistCloseTabRequested(path));
  }

  void _toggleLeftMenu() {
    setState(() => _leftMenuCollapsed = !_leftMenuCollapsed);
  }

  void _toggleAgentPane() {
    setState(() => _agentCollapsed = !_agentCollapsed);
  }

  void _shortcutNewFile() {
    final bloc = context.read<CodingAssistBloc>();
    if (bloc.state.workspaceRoot == null) return;
    final menu = _leftMenuKey.currentState;
    final parent =
        menu?.createParentDirForNewEntry() ??
        _codingCreateParentDir(
          selectedPath: null,
          selectedIsDirectory: false,
          activeTabPath: bloc.state.activeTabPath,
        );
    menu?.expandFolderSection();
    bloc.add(
      CodingAssistCreateUntitledFileRequested(parentRelativeDir: parent),
    );
  }

  void _shortcutFind() {
    final state = context.read<CodingAssistBloc>().state;
    if (state.activeTabPath == null) return;
    final tab = state.openTabs
        .where((item) => item.relativePath == state.activeTabPath)
        .firstOrNull;
    if (tab?.imagePreview == true || tab?.flowDiagram == true) return;
    final collapsed = _editorController.selection.isCollapsed;
    final query = collapsed
        ? codingAssistEditorSearchQuery(_editorController)
        : null;
    final symbolQuery = query != null && codingAssistSearchQueryHasSymbol(query)
        ? query
        : null;
    _findController.findMode();
    // 選択がないとき re_editor は前回の検索語を残す。記号上ならその列を検索語にする。
    if (symbolQuery != null) {
      _findController.findInputController.value = TextEditingValue(
        text: symbolQuery,
        selection: TextSelection(
          baseOffset: 0,
          extentOffset: symbolQuery.length,
        ),
      );
    }
  }

  void _shortcutSave() {
    final state = context.read<CodingAssistBloc>().state;
    final path = state.activeTabPath;
    if (path == null) return;
    final tab = state.openTabs
        .where((item) => item.relativePath == path)
        .firstOrNull;
    if (tab?.imagePreview == true) return;
    if (tab?.flowDiagram == true &&
        _editorPaneKey.currentState?.isFlowLoadError(path) == true) {
      return;
    }
    context.read<CodingAssistBloc>().add(CodingAssistSaveTabRequested(path));
  }

  void _shortcutWorkspaceSearch() {
    _shortcutWorkspaceSearchFrom(_editorController);
  }

  void _shortcutWorkspaceSearchFrom(CodeLineEditingController controller) {
    final selected = !controller.selection.isCollapsed
        ? controller.selectedText.trim().split('\n').first.trim()
        : '';
    final query = selected.isEmpty ? null : selected;
    _openWorkspaceSearch(query: query, runSearch: query != null);
  }

  /// ⌘クリック: 選択、なければキャレット下の識別子または記号列で検索。
  void _shortcutWorkspaceSearchFromClickOf(
    CodeLineEditingController controller,
  ) {
    final query = codingAssistEditorSearchQuery(controller);
    _openWorkspaceSearch(query: query, runSearch: query != null);
  }

  void _openWorkspaceSearch({String? query, bool runSearch = false}) {
    void invoke() {
      _leftMenuKey.currentState?.openWorkspaceSearch(
        query: query,
        runSearch: runSearch,
      );
    }

    if (_leftMenuCollapsed) {
      setState(() => _leftMenuCollapsed = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        invoke();
      });
      return;
    }
    invoke();
  }

  Map<ShortcutActivator, VoidCallback> _pageShortcutBindings() {
    return {
      const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _shortcutSave,
      const SingleActivator(LogicalKeyboardKey.keyS, control: true):
          _shortcutSave,
      const SingleActivator(LogicalKeyboardKey.keyW, meta: true):
          _closeActiveTab,
      const SingleActivator(LogicalKeyboardKey.keyW, control: true):
          _closeActiveTab,
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true):
          _shortcutNewFile,
      const SingleActivator(LogicalKeyboardKey.keyN, control: true):
          _shortcutNewFile,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _shortcutFind,
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _shortcutFind,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true, shift: true):
          _shortcutWorkspaceSearch,
      const SingleActivator(
        LogicalKeyboardKey.keyF,
        control: true,
        shift: true,
      ): _shortcutWorkspaceSearch,
      const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
          _toggleLeftMenu,
      const SingleActivator(LogicalKeyboardKey.keyB, control: true):
          _toggleLeftMenu,
      const SingleActivator(LogicalKeyboardKey.keyB, meta: true, shift: true):
          _toggleAgentPane,
      const SingleActivator(
        LogicalKeyboardKey.keyB,
        control: true,
        shift: true,
      ): _toggleAgentPane,
      const SingleActivator(LogicalKeyboardKey.keyL, meta: true, alt: true):
          _alignIndent,
      const SingleActivator(LogicalKeyboardKey.keyL, control: true, alt: true):
          _alignIndent,
    };
  }

  void _attachSelection(BuildContext context) {
    final path = context.read<CodingAssistBloc>().state.activeTabPath;
    if (path == null) return;
    final selection = _editorController.selection;
    if (selection.isCollapsed) return;
    final text = _editorController.selectedText;
    if (text.isEmpty) return;
    context.read<CodingAssistBloc>().add(
      CodingAssistSelectionAttached(
        CodingAttachedSelection(
          relativePath: path,
          startLine: selection.startIndex + 1,
          endLine: selection.endIndex + 1,
          selectedText: text,
        ),
      ),
    );
  }

  /// プログラム分析用。取り込みが空のときのフォールバック（表示中タブ）。
  CodingAttachedOpenFile? _activeEditorAttachment() {
    final state = context.read<CodingAssistBloc>().state;
    final path = state.activeTabPath;
    if (path == null) return null;
    final tab = state.openTabs
        .where((item) => item.relativePath == path)
        .firstOrNull;
    if (tab?.imagePreview == true || tab?.flowDiagram == true) return null;
    return CodingAttachedOpenFile(
      relativePath: path,
      content: _editorController.text,
    );
  }

  /// いま開いているエディタの選択範囲を、提案の新側ソースで機械置換する。
  /// 提案パスとアクティブタブの一致は問わない（Agent のパス誤りでも人手で差し替え可能）。
  Future<void> _replaceSelectionWithProposal(
    BuildContext context,
    CodingProposedPatch patch,
  ) async {
    final bloc = context.read<CodingAssistBloc>();
    final state = bloc.state;
    final active = state.activeTabPath?.replaceAll('\\', '/');
    final proposed = patch.relativePath.replaceAll('\\', '/');
    final activeTab = state.openTabs
        .where((item) => item.relativePath == state.activeTabPath)
        .firstOrNull;
    if (active == null ||
        activeTab?.imagePreview == true ||
        activeTab?.flowDiagram == true) {
      await showBrandConfirmDialog(
        context: context,
        title: '選択範囲を置換',
        message: '置換先のテキストファイルをタブで開いて、範囲を選択してから押してください',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }
    final selection = _editorController.selection;
    if (selection.isCollapsed || _editorController.selectedText.isEmpty) {
      await showBrandConfirmDialog(
        context: context,
        title: '選択範囲を置換',
        message: 'いま開いているエディタで、置換したい範囲を選択してから押してください',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }
    final replacement = codingAssistPatchReplacementBody(patch);
    if (replacement == null || replacement.isEmpty) {
      await showBrandConfirmDialog(
        context: context,
        title: '選択範囲を置換',
        message:
            '提案から置換用の新ソースを取り出せませんでした。'
            'カードの「ソースをコピー」で貼り付けるか、現状で再提案してください',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }

    _editorController.replaceSelection(replacement);
    _finishEditorPatchApply(
      context,
      bloc: bloc,
      active: active,
      proposed: proposed,
      patchId: patch.id,
      doneLabel: '選択範囲を置換しました',
    );
  }

  /// 新規挿入案を、提案の `挿入行` の先頭へ入れる（カーソル位置フォールバックなし）。
  Future<void> _insertAtSuggestedLineWithProposal(
    BuildContext context,
    CodingProposedPatch patch,
  ) async {
    final bloc = context.read<CodingAssistBloc>();
    final state = bloc.state;
    final active = state.activeTabPath?.replaceAll('\\', '/');
    final proposed = patch.relativePath.replaceAll('\\', '/');
    final suggestedLine = patch.suggestedInsertLine;
    if (suggestedLine == null || suggestedLine < 1) {
      await showBrandConfirmDialog(
        context: context,
        title: '提案行に挿入',
        message:
            '挿入位置（前後文脈または挿入行）が無いため適用できません。'
            'カードの「位置付きで再提案」を使ってください',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }
    final activeTab = state.openTabs
        .where((item) => item.relativePath == state.activeTabPath)
        .firstOrNull;
    if (active == null ||
        activeTab?.imagePreview == true ||
        activeTab?.flowDiagram == true) {
      await showBrandConfirmDialog(
        context: context,
        title: '提案行に挿入',
        message:
            '挿入先のテキストファイルをタブで開いてから押してください'
            '（提案: ${patch.relativePath} の $suggestedLine 行目）',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }
    final body = codingAssistPatchReplacementBody(patch);
    if (body == null || body.isEmpty) {
      await showBrandConfirmDialog(
        context: context,
        title: '提案行に挿入',
        message:
            '提案から挿入用のソースを取り出せませんでした。'
            'カードの「ソースをコピー」で貼り付けるか、現状で再提案してください',
        cancelLabel: '閉じる',
        confirmLabel: 'OK',
      );
      return;
    }

    final CodeLineSelection insertAt;
    var insertText = body;
    final lines = _editorController.codeLines;
    final lineCount = lines.length;
    if (lineCount <= 0) {
      insertAt = const CodeLineSelection.collapsed(index: 0, offset: 0);
    } else if (suggestedLine > lineCount) {
      // 提案行が末尾超え → 最終行の末尾へ追記
      final last = lineCount - 1;
      insertAt = CodeLineSelection.collapsed(
        index: last,
        offset: lines[last].length,
      );
      if (!insertText.startsWith('\n')) {
        insertText = '\n$insertText';
      }
    } else {
      insertAt = CodeLineSelection.collapsed(
        index: suggestedLine - 1,
        offset: 0,
      );
    }
    if (!insertText.endsWith('\n')) {
      insertText = '$insertText\n';
    }
    _editorController.replaceSelection(insertText, insertAt);
    _finishEditorPatchApply(
      context,
      bloc: bloc,
      active: active,
      proposed: proposed,
      patchId: patch.id,
      doneLabel: '$suggestedLine 行目へ挿入しました',
    );
  }

  void _finishEditorPatchApply(
    BuildContext context, {
    required CodingAssistBloc bloc,
    required String active,
    required String proposed,
    required String patchId,
    required String doneLabel,
  }) {
    final content = _editorController.text;
    bloc.add(
      CodingAssistTabContentChanged(relativePath: active, content: content),
    );
    // カード適用はエディタ更新に続けてディスクへ保存する。
    bloc.add(CodingAssistSaveTabRequested(active));
    // カードは消さず適用済みとして残す
    bloc.add(CodingAssistMarkPatchAppliedRequested(patchId));
    if (!context.mounted) return;
    final pathNote = active == proposed ? active : '$active（提案パス: $proposed）';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$doneLabel: $pathNote（保存しました）')));
  }

  Future<void> _pickFolder(BuildContext context) async {
    final bloc = context.read<CodingAssistBloc>();
    if (bloc.state.workspaceRoot != null) {
      final ok = await showBrandConfirmDialog(
        context: context,
        title: 'フォルダを開く',
        message: '開いているフォルダを閉じて、選んだフォルダだけを開きます',
        confirmLabel: '開く',
      );
      if (!ok || !context.mounted) return;
    }
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'プロジェクトフォルダを選択',
    );
    if (path == null || !context.mounted) return;
    context.read<CodingAssistBloc>().add(
      CodingAssistOpenWorkspaceRequested(path),
    );
  }

  Future<void> _pickAdditionalFolder(BuildContext context) async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'プロジェクトフォルダを追加',
    );
    if (path == null || !context.mounted) return;
    context.read<CodingAssistBloc>().add(
      CodingAssistAddWorkspaceFolderRequested(path),
    );
  }

  Future<void> _pickNovelFolder(BuildContext context) async {
    final bloc = context.read<CodingAssistBloc>();
    if (bloc.state.workspaceRoot != null) {
      final ok = await showBrandConfirmDialog(
        context: context,
        title: '小説ワークスペースを開く',
        message: '開いているフォルダを閉じて、選んだフォルダだけを開きます',
        confirmLabel: '開く',
      );
      if (!ok || !context.mounted) return;
    }
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: '小説ワークスペースのフォルダを選択',
    );
    if (path == null || !context.mounted) return;
    context.read<CodingAssistBloc>().add(
      CodingAssistOpenWorkspaceRequested(
        path,
        forceKind: CodingWorkspaceKind.novel,
      ),
    );
  }

  Future<void> _createFlutterProject(BuildContext context) async {
    final path = await showCodingFlutterCreateDialog(context);
    if (path == null || !context.mounted) return;
    context.read<CodingAssistBloc>().add(
      CodingAssistOpenWorkspaceRequested(path),
    );
  }

  void _syncEditor(CodingAssistState state) {
    final pushContent = state.editorBufferEpoch != _boundEditorBufferEpoch;
    _boundEditorBufferEpoch = state.editorBufferEpoch;
    final activeTab = state.openTabs
        .where((item) => item.relativePath == state.activeTabPath)
        .firstOrNull;
    final activeTextPath =
        activeTab == null || activeTab.imagePreview || activeTab.flowDiagram
        ? null
        : state.activeTabPath;
    _tabs.sync(
      activePath: activeTextPath,
      tabs: [
        for (final tab in state.openTabs)
          if (!tab.imagePreview && !tab.flowDiagram)
            (path: tab.relativePath, content: tab.content),
      ],
      replaceText: _replaceEditorText,
      pushContent: pushContent,
    );
    _retireEditorsAfterFrame();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CodingAssistBloc, CodingAssistState>(
      // ストリーミング文字だけは Agent 側 BlocBuilder に任せ、画面全体の再構築を避ける
      buildWhen: (p, c) {
        if (p.streamingText != c.streamingText &&
            p.isGenerating == c.isGenerating &&
            p.isHistoryOpen == c.isHistoryOpen &&
            p.thread?.id == c.thread?.id &&
            p.thread?.messages.length == c.thread?.messages.length &&
            p.pendingPatches.length == c.pendingPatches.length &&
            p.usedTokens == c.usedTokens &&
            p.warningLevel == c.warningLevel &&
            p.agentStatusMessage == c.agentStatusMessage &&
            p.agentProgress == c.agentProgress &&
            p.mtpDraftFileName == c.mtpDraftFileName &&
            p.workspaceStatusMessage == c.workspaceStatusMessage &&
            p.draft == c.draft &&
            p.isLlmBusy == c.isLlmBusy &&
            p.localLlm.codingCustomModelId == c.localLlm.codingCustomModelId &&
            p.localLlm.codingCustomGgufFileName ==
                c.localLlm.codingCustomGgufFileName &&
            p.uiFontSizes == c.uiFontSizes &&
            p.autoSleepSettings == c.autoSleepSettings &&
            p.autoSleepArmed == c.autoSleepArmed &&
            p.autoSleepDeadline == c.autoSleepDeadline &&
            p.indentSize == c.indentSize &&
            p.localLlm.codingThinkingEnabled ==
                c.localLlm.codingThinkingEnabled &&
            p.strata.thinkingEffort == c.strata.thinkingEffort &&
            p.codingBackend == c.codingBackend) {
          return false;
        }
        return true;
      },
      listenWhen: (p, c) =>
          (p.errorMessage != c.errorMessage && c.errorMessage != null) ||
          p.screenDesignQuestion != c.screenDesignQuestion ||
          p.activeTabPath != c.activeTabPath ||
          // 手入力の本文更新では sync しない（IME 巻き戻し防止）。
          // タブ構成の変化とディスク等からの押し込み（editorBufferEpoch）だけ見る。
          !_sameEditorTabPaths(p.openTabs, c.openTabs) ||
          p.editorBufferEpoch != c.editorBufferEpoch ||
          p.draftEpoch != c.draftEpoch ||
          p.indentSize != c.indentSize ||
          p.revealLine != c.revealLine ||
          p.revealOffset != c.revealOffset ||
          p.revealLength != c.revealLength ||
          p.treeRevealPath != c.treeRevealPath ||
          p.workspaceRoot != c.workspaceRoot ||
          _languageServerKey(p) != _languageServerKey(c),
      listener: (context, state) {
        if (state.treeRevealPath != null && _leftMenuCollapsed) {
          setState(() => _leftMenuCollapsed = false);
        }
        // ignore: discarded_futures
        _syncDartLsp(state);
        _rebindEditorIndent(state.indentSize);
        _syncEditor(state);
        if (state.draftEpoch != _boundDraftEpoch) {
          _boundDraftEpoch = state.draftEpoch;
          _draftController.value = TextEditingValue(
            text: state.draft,
            selection: TextSelection.collapsed(offset: state.draft.length),
          );
        }
        final question = state.screenDesignQuestion;
        if (question != null && !_screenDesignDialogOpen) {
          _screenDesignDialogOpen = true;
          final bloc = context.read<CodingAssistBloc>();
          // ignore: discarded_futures
          _showScreenDesignQuestionDialog(context, question).then((answer) {
            _screenDesignDialogOpen = false;
            bloc.add(
              answer ?? const CodingAssistScreenDesignAnswered(cancel: true),
            );
          });
        }
        final err = state.errorMessage;
        if (err != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(err)));
          context.read<CodingAssistBloc>().add(
            const CodingAssistErrorConsumed(),
          );
        }
      },
      builder: (context, state) {
        final splitPath = _editorPaneKey.currentState?.splitPath;
        final splitBuffer = _editorPaneKey.currentState?.splitController?.text;
        final unsaved = codingEditorHasUnsavedChanges(
          tabs: state.openTabs,
          editorPath: _tabs.activePath,
          editorBuffer: _editorController.text,
          secondPath: splitPath,
          secondBuffer: splitBuffer,
        );
        return PopScope(
          canPop: _allowPop || !unsaved,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            _confirmDiscardAndLeave(context);
          },
          child: CallbackShortcuts(
            bindings: _pageShortcutBindings(),
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: Column(
                  children: [
                    _Toolbar(
                      state: state,
                      customModels: _customModels,
                      onOpenFolder: () => _pickFolder(context),
                      onOpenNovelFolder: () => _pickNovelFolder(context),
                      onOpenEngineSettings: () => _openEngineSettings(context),
                      onOpenCustomPrompts: () => _openCustomPrompts(context),
                    ),
                    Expanded(
                      child: state.isLoading
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const CircularProgressIndicator(),
                                const SizedBox(height: 16),
                                const Text('Agent起動中'),
                              ],
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final showKeywords =
                                    CodingNovelKeywords.paneVisible(
                                      state.index?.kind,
                                    );
                                final maxAgent = (_agentWidthMax).clamp(
                                  _agentWidthMin,
                                  constraints.maxWidth * 0.55,
                                );
                                final agentW = _agentCollapsed
                                    ? _agentCollapsedWidth
                                    : _agentWidth.clamp(
                                        _agentWidthMin,
                                        maxAgent,
                                      );
                                final maxKeywords = (_keywordsWidthMax).clamp(
                                  _keywordsWidthMin,
                                  constraints.maxWidth * 0.4,
                                );
                                final keywordsW = !showKeywords
                                    ? 0.0
                                    : (_keywordsCollapsed
                                          ? _keywordsCollapsedWidth
                                          : _keywordsWidth.clamp(
                                              _keywordsWidthMin,
                                              maxKeywords,
                                            ));
                                final keywordLabel =
                                    state.workspaceFolders.length > 1
                                    ? state.workspaceFolders.first.label
                                    : null;
                                final keywordsContent =
                                    state.openTabs
                                        .where(
                                          (t) =>
                                              CodingNovelKeywords.isKeywordsPath(
                                                t.relativePath,
                                                workspaceLabel: keywordLabel,
                                              ),
                                        )
                                        .map((t) => t.content)
                                        .firstOrNull ??
                                    state.novelKeywordsContent ??
                                    '';
                                return Row(
                                  children: [
                                    SizedBox(
                                      width: _leftMenuCollapsed
                                          ? _leftMenuCollapsedWidth
                                          : _leftMenuWidth,
                                      child: _leftMenuCollapsed
                                          ? _LeftMenuCollapsedStrip(
                                              onExpand: () => setState(
                                                () =>
                                                    _leftMenuCollapsed = false,
                                              ),
                                            )
                                          : _LeftMenuPane(
                                              key: _leftMenuKey,
                                              state: state,
                                              onOpenRecent: (recent) => context
                                                  .read<CodingAssistBloc>()
                                                  .add(
                                                    recent.roots.length <= 1
                                                        ? CodingAssistOpenWorkspaceRequested(
                                                            recent.anchor,
                                                          )
                                                        : CodingAssistOpenWorkspaceSetRequested(
                                                            recent.roots,
                                                          ),
                                                  ),
                                              onAddFolder: () =>
                                                  _pickAdditionalFolder(
                                                    context,
                                                  ),
                                              onOpenFolder: () =>
                                                  _pickFolder(context),
                                              onOpenNovelFolder: () =>
                                                  _pickNovelFolder(context),
                                              onCreateFlutterProject: () =>
                                                  _createFlutterProject(
                                                    context,
                                                  ),
                                              onCollapse: () => setState(
                                                () => _leftMenuCollapsed = true,
                                              ),
                                            ),
                                    ),
                                    const VerticalDivider(width: 1),
                                    Expanded(
                                      child: _EditorPane(
                                        key: _editorPaneKey,
                                        state: state,
                                        controller: _editorController,
                                        findController: _findController,
                                        dartLsp: _dartLsp,
                                        swiftLsp: _swiftLsp,
                                        clangdLsp: _clangdLsp,
                                        minimapCollapsed: _minimapCollapsed,
                                        onToggleMinimap: () => setState(
                                          () => _minimapCollapsed =
                                              !_minimapCollapsed,
                                        ),
                                        onSave: _shortcutSave,
                                        onAlignIndent: _alignIndentOf,
                                        onWorkspaceSearch:
                                            _shortcutWorkspaceSearchFrom,
                                        onWorkspaceSearchFromClick:
                                            _shortcutWorkspaceSearchFromClickOf,
                                        onToggleAgent: _toggleAgentPane,
                                        onChanged: (path, value) {
                                          if (_applyingEditorText) return;
                                          context.read<CodingAssistBloc>().add(
                                            CodingAssistTabContentChanged(
                                              relativePath: path,
                                              content: value,
                                            ),
                                          );
                                        },
                                        controllerFor: (path) {
                                          final tab = state.openTabs
                                              .where(
                                                (item) =>
                                                    item.relativePath == path,
                                              )
                                              .firstOrNull;
                                          if (tab == null ||
                                              tab.imagePreview ||
                                              tab.flowDiagram) {
                                            return null;
                                          }
                                          return _tabs.controllerFor(
                                            path,
                                            tab.content,
                                          );
                                        },
                                      ),
                                    ),
                                    if (showKeywords) ...[
                                      if (!_keywordsCollapsed)
                                        _AgentResizeHandle(
                                          onDrag: (dx) {
                                            setState(() {
                                              _keywordsWidth =
                                                  (_keywordsWidth - dx).clamp(
                                                    _keywordsWidthMin,
                                                    maxKeywords,
                                                  );
                                            });
                                          },
                                        )
                                      else
                                        const VerticalDivider(width: 1),
                                      SizedBox(
                                        width: keywordsW,
                                        child: _keywordsCollapsed
                                            ? _NovelKeywordsCollapsedStrip(
                                                onExpand: () => setState(
                                                  () => _keywordsCollapsed =
                                                      false,
                                                ),
                                              )
                                            : _NovelKeywordsPane(
                                                content: keywordsContent,
                                                onCollapse: () => setState(
                                                  () =>
                                                      _keywordsCollapsed = true,
                                                ),
                                                onOpenFile: () => context
                                                    .read<CodingAssistBloc>()
                                                    .add(
                                                      const CodingAssistOpenFileRequested(
                                                        CodingNovelKeywords
                                                            .relativePath,
                                                      ),
                                                    ),
                                                onRefresh: () => context
                                                    .read<CodingAssistBloc>()
                                                    .add(
                                                      const CodingAssistNovelKeywordsReloadRequested(),
                                                    ),
                                              ),
                                      ),
                                    ],
                                    if (!_agentCollapsed)
                                      _AgentResizeHandle(
                                        onDrag: (dx) {
                                          setState(() {
                                            _agentWidth = (_agentWidth - dx)
                                                .clamp(
                                                  _agentWidthMin,
                                                  maxAgent,
                                                );
                                          });
                                        },
                                      )
                                    else
                                      const VerticalDivider(width: 1),
                                    SizedBox(
                                      width: agentW,
                                      child: _agentCollapsed
                                          ? _AgentCollapsedStrip(
                                              onExpand: () => setState(
                                                () => _agentCollapsed = false,
                                              ),
                                            )
                                          : _ChatPane(
                                              draftController: _draftController,
                                              hasEditorSelection:
                                                  _hasEditorSelection,
                                              onAttachSelection: () =>
                                                  _attachSelection(context),
                                              onReplaceSelectionWithProposal:
                                                  (patch) =>
                                                      _replaceSelectionWithProposal(
                                                        context,
                                                        patch,
                                                      ),
                                              onInsertAtSuggestedLineWithProposal:
                                                  (patch) =>
                                                      _insertAtSuggestedLineWithProposal(
                                                        context,
                                                        patch,
                                                      ),
                                              activeEditorAttachment:
                                                  _activeEditorAttachment,
                                              onCollapse: () => setState(
                                                () => _agentCollapsed = true,
                                              ),
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                    _StatusBar(
                      state: state,
                      dartLspStatus: _dartLsp.statusMessage,
                      swiftLspStatus: _swiftLsp.statusMessage,
                      dartServerRunning: _dartLsp.isReady,
                      swiftServerRunning: _swiftLsp.isReady,
                      clangdLspStatus: _clangdLsp.statusMessage,
                      clangdServerRunning: _clangdLsp.isReady,
                      swiftSchemes: _swiftLsp.schemes,
                      swiftScheme: _swiftLsp.selectedScheme,
                      onSelectSwiftScheme: (scheme) {
                        _swiftLsp.selectScheme(scheme);
                      },
                      onStartLlm: () {
                        context.read<CodingAssistBloc>().add(
                          const CodingAssistLlmStartRequested(),
                        );
                      },
                      onStopLlm: () {
                        context.read<CodingAssistBloc>().add(
                          const CodingAssistLlmStopRequested(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDiscardAndLeave(BuildContext context) async {
    if (_leaveCheckOpen || _allowPop) return;
    final state = context.read<CodingAssistBloc>().state;
    final unsaved = codingEditorHasUnsavedChanges(
      tabs: state.openTabs,
      editorPath: _tabs.activePath,
      editorBuffer: _editorController.text,
    );
    if (unsaved) {
      _leaveCheckOpen = true;
      final discard = await showBrandConfirmDialog(
        context: context,
        title: '未保存の変更',
        message: 'エディタに未保存の変更があります。破棄して戻りますか？',
        confirmLabel: '破棄して戻る',
        cancelLabel: 'キャンセル',
        isDestructive: true,
      );
      _leaveCheckOpen = false;
      if (!discard || !context.mounted) return;
      await context.read<CodingAssistBloc>().discardUnsavedBackups();
      if (!context.mounted) return;
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.pop();
    });
  }
}
