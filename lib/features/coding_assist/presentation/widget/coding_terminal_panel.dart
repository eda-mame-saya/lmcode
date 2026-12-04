import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../../../../theme.dart';
import '../../domain/coding_flutter_launch.dart';
import '../../domain/coding_terminal_shell.dart';

sealed class _FlutterMenuPick {
  const _FlutterMenuPick();
}

final class _FlutterMenuSelect extends _FlutterMenuPick {
  const _FlutterMenuSelect(this.name);
  final String name;
}

enum _FlutterRunKind { run, hotReload, clean }

final class _FlutterMenuCommand extends _FlutterMenuPick {
  const _FlutterMenuCommand(this.kind);
  final _FlutterRunKind kind;
}

/// エディタ下部の折りたたみ式ターミナル（PTY + xterm）。
///
/// 初期 cwd は [workingDirectory]（WS 選択時はそのルート、未選択時はホーム）。
/// 折りたたみ時もシェルは維持する。
class CodingTerminalPanel extends StatefulWidget {
  const CodingTerminalPanel({
    super.key,
    required this.workingDirectory,
    required this.collapsed,
    required this.height,
    required this.onToggleCollapsed,
    required this.onHeightDrag,
    this.flutterWorkspace = false,
  });

  final String workingDirectory;
  final bool collapsed;
  final double height;
  final VoidCallback onToggleCollapsed;
  final ValueChanged<double> onHeightDrag;

  /// Flutter WS のときだけヘッダに Run 類の ⋯ を出す。
  final bool flutterWorkspace;

  static const headerHeight = 32.0;
  static const resizeHandleHeight = 6.0;
  static const heightMin = 120.0;
  static const heightDefault = 200.0;

  /// 最大化時に中央ペインへ残すエディタ側の最小高さ。
  /// 0 ならターミナルをエディタ部上端まで広げられる。
  static const editorFloorWhenMaximized = 0.0;

  @override
  State<CodingTerminalPanel> createState() => _CodingTerminalPanelState();
}

class _CodingTerminalPanelState extends State<CodingTerminalPanel> {
  late final Terminal _terminal;
  late final TerminalController _terminalController;
  late final FocusNode _focusNode;
  final GlobalKey<TerminalViewState> _terminalViewKey =
      GlobalKey<TerminalViewState>();
  Pty? _pty;
  String? _startError;
  bool _exited = false;
  final GlobalKey _flutterMenuKey = GlobalKey();
  CodingFlutterLaunchCatalog _launchCatalog =
      CodingFlutterLaunchCatalog.fallback;
  String? _selectedLaunchName;

  /// 自前ドラッグ選択の開始位置（グローバル座標）。
  /// xterm 内蔵 Pan がジェスチャ競合で効かない場合のフォールバック。
  Offset? _dragSelectOrigin;
  int? _dragSelectPointer;
  bool _dragSelectActive = false;

  /// VS Code 風の選択ハイライト（半透明青）。defaultTheme の薄い灰より視認しやすい。
  static const _terminalTheme = TerminalTheme(
    cursor: Color(0xAAAEAFAD),
    selection: Color(0x662646A4),
    foreground: Color(0xFFCCCCCC),
    background: Color(0xFF1E1E1E),
    black: Color(0xFF000000),
    red: Color(0xFFCD3131),
    green: Color(0xFF0DBC79),
    yellow: Color(0xFFE5E510),
    blue: Color(0xFF2472C8),
    magenta: Color(0xFFBC3FBC),
    cyan: Color(0xFF11A8CD),
    white: Color(0xFFE5E5E5),
    brightBlack: Color(0xFF666666),
    brightRed: Color(0xFFF14C4C),
    brightGreen: Color(0xFF23D18B),
    brightYellow: Color(0xFFF5F543),
    brightBlue: Color(0xFF3B8EEA),
    brightMagenta: Color(0xFFD670D6),
    brightCyan: Color(0xFF29B8DB),
    brightWhite: Color(0xFFFFFFFF),
    searchHitBackground: Color(0xFFFFFF2B),
    searchHitBackgroundCurrent: Color(0xFF31FF26),
    searchHitForeground: Color(0xFF000000),
  );

  @override
  void initState() {
    super.initState();
    _terminal = Terminal(maxLines: 10000);
    // pointerInputs は端末アプリへのマウス報告用。選択ジェスチャ自体は別経路。
    _terminalController = TerminalController(
      pointerInputs: const PointerInputs({PointerInput.tap}),
    );
    _focusNode = FocusNode(debugLabel: 'codingTerminal');
    _focusNode.addListener(_onFocusChanged);
    _terminal.onOutput = _onTerminalOutput;
    _terminal.onResize = _onTerminalResize;
    _startShell();
    if (widget.flutterWorkspace) {
      _loadLaunchConfigs();
    }
  }

  @override
  void didUpdateWidget(covariant CodingTerminalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workingDirectory != widget.workingDirectory) {
      _restartShell();
    }
    if (widget.flutterWorkspace &&
        (oldWidget.workingDirectory != widget.workingDirectory ||
            !oldWidget.flutterWorkspace)) {
      _loadLaunchConfigs();
    }
    if (oldWidget.collapsed && !widget.collapsed) {
      // 展開直後に IME 用 TextInput を開き直す。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureInputConnection();
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _killPty();
    _terminalController.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      _ensureInputConnection();
    }
  }

  /// xterm の CustomTextEdit は focus 時に `consumeKeyboardToken` が無いと
  /// TextInput を開かないことがある。明示的に [TerminalViewState.requestKeyboard]
  /// を呼び、日本語 IME 用の接続を確保する。
  void _ensureInputConnection() {
    _terminalViewKey.currentState?.requestKeyboard();
  }

  /// [TerminalViewState.renderTerminal] が未レイアウトだと例外になる。
  bool _selectCharacters(Offset globalStart, [Offset? globalEnd]) {
    final state = _terminalViewKey.currentState;
    if (state == null) return false;
    try {
      final render = state.renderTerminal;
      final start = render.globalToLocal(globalStart);
      if (globalEnd == null) {
        render.selectCharacters(start);
      } else {
        render.selectCharacters(start, render.globalToLocal(globalEnd));
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse &&
        event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus) {
      return;
    }
    if (event.buttons & kPrimaryButton == 0) return;

    _dragSelectPointer = event.pointer;
    _dragSelectOrigin = event.position;
    _dragSelectActive = false;
    _focusNode.requestFocus();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_dragSelectPointer != event.pointer) return;
    if (event.buttons & kPrimaryButton == 0) return;
    final origin = _dragSelectOrigin;
    if (origin == null) return;

    final distance = (event.position - origin).distance;
    if (!_dragSelectActive) {
      // スロップ未満はクリック扱い（ダブルクリック単語選択を潰さない）。
      if (distance < kTouchSlop) return;
      _dragSelectActive = true;
    }
    _selectCharacters(origin, event.position);
  }

  void _onPointerUp(PointerUpEvent event) {
    if (_dragSelectPointer != event.pointer) return;
    final origin = _dragSelectOrigin;
    final wasDragging = _dragSelectActive;
    _dragSelectPointer = null;
    _dragSelectOrigin = null;
    _dragSelectActive = false;

    if (!wasDragging) {
      // クリックのみ: 選択のクリア／単語選択は xterm 側に任せる。
      _ensureInputConnection();
      return;
    }
    if (origin != null) {
      _selectCharacters(origin, event.position);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_dragSelectPointer != event.pointer) return;
    _dragSelectPointer = null;
    _dragSelectOrigin = null;
    _dragSelectActive = false;
  }

  void _onTerminalOutput(String data) {
    final pty = _pty;
    if (pty == null) return;
    pty.write(Uint8List.fromList(utf8.encode(data)));
  }

  void _onTerminalResize(
    int width,
    int height,
    int pixelWidth,
    int pixelHeight,
  ) {
    final pty = _pty;
    if (pty == null) return;
    if (width <= 0 || height <= 0) return;
    pty.resize(height, width);
  }

  void _killPty() {
    final pty = _pty;
    _pty = null;
    if (pty == null) return;
    try {
      pty.kill();
    } catch (_) {}
  }

  void _restartShell() {
    _killPty();
    _terminal.buffer.clear();
    _terminal.setCursor(0, 0);
    _terminalController.clearSelection();
    _dragSelectPointer = null;
    _dragSelectOrigin = null;
    _dragSelectActive = false;
    setState(() {
      _startError = null;
      _exited = false;
    });
    _startShell();
  }

  void _startShell() {
    final cwd = widget.workingDirectory;
    if (cwd.trim().isEmpty) {
      setState(() => _startError = '作業ディレクトリが未設定です');
      return;
    }
    try {
      final executable = CodingTerminalShell.executable();
      final arguments = CodingTerminalShell.arguments();
      final pty = Pty.start(
        executable,
        arguments: arguments,
        workingDirectory: cwd,
        environment: Platform.environment,
        rows: _terminal.viewHeight > 0 ? _terminal.viewHeight : 24,
        columns: _terminal.viewWidth > 0 ? _terminal.viewWidth : 80,
      );
      _pty = pty;
      pty.output.listen(
        (data) {
          if (!mounted) return;
          _terminal.write(utf8.decode(data, allowMalformed: true));
        },
        onError: (Object e) {
          if (!mounted) return;
          _terminal.write('\r\n[ターミナル出力エラー] $e\r\n');
        },
      );
      pty.exitCode.then((code) {
        if (!mounted) return;
        setState(() => _exited = true);
        _terminal.write('\r\n[シェル終了: $code] 再起動ボタンで再開できます。\r\n');
      });
      // ログインシェルのプロファイルが cwd を変える場合があるため明示移動。
      final escaped = cwd.replaceAll("'", "'\\''");
      pty.write(Uint8List.fromList(utf8.encode("cd '$escaped'\n")));
    } catch (e) {
      setState(() => _startError = 'ターミナルを起動できませんでした: $e');
    }
  }

  String? _selectedText() {
    final selection = _terminalController.selection;
    if (selection == null) return null;
    final text = _terminal.buffer.getText(selection);
    if (text.isEmpty) return null;
    return text;
  }

  Future<bool> _copySelection() async {
    final text = _selectedText();
    if (text == null) return false;
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    _terminal.paste(text);
    _terminalController.clearSelection();
    _ensureInputConnection();
  }

  Future<void> _onSecondaryTap(TapDownDetails details, CellOffset _) async {
    final selection = _selectedText();
    if (selection != null) {
      final copied = await _copySelection();
      if (copied && mounted) {
        _terminalController.clearSelection();
      }
      return;
    }
    await _pasteClipboard();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final isMeta = HardwareKeyboard.instance.isMetaPressed;
    final isControl = HardwareKeyboard.instance.isControlPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;
    final isAlt = HardwareKeyboard.instance.isAltPressed;
    if (isAlt) return KeyEventResult.ignored;

    final key = event.logicalKey;

    final hasSelection = _selectedText() != null;

    // コピー: macOS ⌘C／他 Ctrl+Shift+C。
    // 選択中の Ctrl+C もコピー（無選択なら後続でシェル割り込みへ）。
    final copyChord =
        key == LogicalKeyboardKey.keyC &&
        !isAlt &&
        ((isMeta && !isControl && !isShift) ||
            (isControl && isShift && !isMeta) ||
            (isControl && !isShift && !isMeta && hasSelection));
    if (copyChord && hasSelection) {
      _copySelection();
      return KeyEventResult.handled;
    }

    // ペースト: macOS ⌘V／他 Ctrl+V・Ctrl+Shift+V。
    final pasteChord =
        key == LogicalKeyboardKey.keyV &&
        !isAlt &&
        ((isMeta && !isControl && !isShift) || (isControl && !isMeta));
    if (pasteChord) {
      _pasteClipboard();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> _loadLaunchConfigs() async {
    final catalog = await CodingFlutterLaunchCatalog.loadFromWorkspace(
      widget.workingDirectory,
    );
    if (!mounted) return;
    setState(() => _launchCatalog = catalog);
  }

  CodingFlutterLaunchConfig _selectedConfig() {
    final name = _selectedLaunchName;
    if (name != null) {
      for (final config in _launchCatalog.configs) {
        if (config.name == name) return config;
      }
    }
    return _launchCatalog.configs.first;
  }

  bool get _shellReady => _pty != null && !_exited && _startError == null;

  void _ensureExpanded() {
    if (widget.collapsed) widget.onToggleCollapsed();
  }

  void _sendToPty(String data) {
    final pty = _pty;
    if (pty == null || _exited) return;
    pty.write(Uint8List.fromList(utf8.encode(data)));
  }

  void _sendTerminalCommand(String data) {
    _sendToPty(data);
    _ensureExpanded();
    _focusNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureInputConnection();
    });
  }

  Future<void> _openFlutterRunMenu() async {
    await _loadLaunchConfigs();
    if (!mounted) return;
    final button =
        _flutterMenuKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (button == null || overlay == null) return;
    final selected = _selectedConfig();
    final showConfigs =
        _launchCatalog.configs.length > 1 ||
        _launchCatalog.configs.first.name !=
            CodingFlutterLaunchConfig.fallback.name;
    final items = <PopupMenuEntry<_FlutterMenuPick>>[
      if (_launchCatalog.parseError)
        const PopupMenuItem<_FlutterMenuPick>(
          enabled: false,
          child: Text('launch.json を解析できませんでした'),
        ),
      PopupMenuItem(
        value: const _FlutterMenuCommand(_FlutterRunKind.run),
        enabled: _shellReady,
        child: _flutterMenuRow(Icons.play_arrow, 'Run · ${selected.name}'),
      ),
      PopupMenuItem(
        value: const _FlutterMenuCommand(_FlutterRunKind.hotReload),
        enabled: _shellReady && selected.supportsHotReload,
        child: _flutterMenuRow(Icons.bolt, 'Hot reload'),
      ),
      PopupMenuItem(
        value: const _FlutterMenuCommand(_FlutterRunKind.clean),
        enabled: _shellReady,
        child: _flutterMenuRow(Icons.cleaning_services, 'flutter clean'),
      ),
      if (showConfigs) ...[
        const PopupMenuDivider(),
        for (final config in _launchCatalog.configs)
          CheckedPopupMenuItem<_FlutterMenuPick>(
            value: _FlutterMenuSelect(config.name),
            checked: config.name == selected.name,
            child: SizedBox(
              width: 280,
              child: Text(
                config.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    ];
    final pick = await showMenu<_FlutterMenuPick>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(
          button.localToGlobal(Offset.zero, ancestor: overlay),
          button.localToGlobal(
            button.size.bottomRight(Offset.zero),
            ancestor: overlay,
          ),
        ),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
      items: items,
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case _FlutterMenuSelect(:final name):
        setState(() => _selectedLaunchName = name);
      case _FlutterMenuCommand(:final kind):
        switch (kind) {
          case _FlutterRunKind.run:
            _sendTerminalCommand(
              '${_selectedConfig().toFlutterRunCommand()}\n',
            );
          case _FlutterRunKind.hotReload:
            _sendTerminalCommand('r');
          case _FlutterRunKind.clean:
            _sendTerminalCommand('flutter clean\n');
        }
    }
  }

  Widget _flutterMenuRow(IconData icon, String label) {
    return SizedBox(
      width: 300,
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalHeight = widget.collapsed
        ? CodingTerminalPanel.headerHeight
        : widget.height;

    return SizedBox(
      height: totalHeight,
      child: Material(
        color: scheme.surfaceContainerHighest,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.collapsed)
              MouseRegion(
                cursor: SystemMouseCursors.resizeRow,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (details) {
                    widget.onHeightDrag(-details.delta.dy);
                  },
                  child: SizedBox(
                    height: CodingTerminalPanel.resizeHandleHeight,
                    child: Center(
                      child: Container(height: 1, color: scheme.outlineVariant),
                    ),
                  ),
                ),
              ),
            SizedBox(
              height: CodingTerminalPanel.headerHeight,
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: widget.collapsed ? 'ターミナルを展開' : 'ターミナルを折りたたむ',
                      child: InkWell(
                        onTap: widget.onToggleCollapsed,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                widget.collapsed
                                    ? Icons.keyboard_arrow_up
                                    : Icons.keyboard_arrow_down,
                                size: 18,
                              ),
                            ),
                            const Text(
                              'ターミナル',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.workingDirectory,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.flutterWorkspace)
                    IconButton(
                      key: _flutterMenuKey,
                      tooltip: 'Flutter の実行',
                      onPressed: _openFlutterRunMenu,
                      icon: const Icon(Icons.more_horiz, size: 16),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  // TerminalView 全体を setState しないよう、コピーボタンだけ購読する。
                  ListenableBuilder(
                    listenable: _terminalController,
                    builder: (context, _) {
                      if (_terminalController.selection == null) {
                        return const SizedBox.shrink();
                      }
                      return IconButton(
                        tooltip: '選択範囲をコピー',
                        onPressed: () async {
                          await _copySelection();
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      );
                    },
                  ),
                  if (_exited || _startError != null)
                    TextButton(
                      onPressed: _restartShell,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: const TextStyle(fontSize: 11),
                      ),
                      child: const Text('再起動'),
                    )
                  else
                    IconButton(
                      tooltip: 'シェルを再起動',
                      onPressed: _restartShell,
                      icon: const Icon(Icons.refresh, size: 16),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                ],
              ),
            ),
            if (!widget.collapsed)
              Expanded(
                child: ColoredBox(
                  color: AppColors.of(context).terminalBackground,
                  child: _startError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              _startError!,
                              style: TextStyle(
                                color: scheme.error,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        )
                      : Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: _onPointerDown,
                          onPointerMove: _onPointerMove,
                          onPointerUp: _onPointerUp,
                          onPointerCancel: _onPointerCancel,
                          child: TerminalView(
                            _terminal,
                            key: _terminalViewKey,
                            controller: _terminalController,
                            focusNode: _focusNode,
                            theme: _terminalTheme,
                            textStyle: const TerminalStyle(
                              fontSize: 12,
                              fontFamily: 'monospace',
                            ),
                            padding: const EdgeInsets.all(6),
                            autofocus: false,
                            // false: TextInputClient 経由で IME（日本語など）を受け付ける。
                            // true だとハードキーのみになり変換入力が効かない。
                            hardwareKeyboardOnly: false,
                            keyboardType: TextInputType.text,
                            backgroundOpacity: 1,
                            onKeyEvent: _onKeyEvent,
                            onSecondaryTapDown: _onSecondaryTap,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
