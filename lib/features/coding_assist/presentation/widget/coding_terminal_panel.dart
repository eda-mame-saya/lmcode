import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../../../../injection.dart';
import '../../../../theme.dart';
import '../../../api_settings/domain/usecases/get_connection_settings.dart';
import '../../data/coding_pio_resolver.dart';
import '../../data/coding_platformio_devices.dart';
import '../../domain/coding_flutter_launch.dart';
import '../../domain/coding_platformio.dart';
import '../../domain/coding_terminal_shell.dart';
import '../bloc/coding_assist_bloc.dart';

enum _TermSession { shell, serial }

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
            this.platformioWorkspace = false,
            this.platformioTargets = const [],
            this.platformioEnv,
            this.onPlatformioEnvChanged,
            this.onPlatformioReload,
    });

    final String workingDirectory;
    final bool collapsed;
    final double height;
    final VoidCallback onToggleCollapsed;
    final ValueChanged<double> onHeightDrag;

    /// Flutter WS のときだけヘッダに Run／Hot reload／clean のアイコンを出す。
    final bool flutterWorkspace;

    /// PlatformIO WS のときだけビルド／書き込み／シリアル切替を出す。
    final bool platformioWorkspace;
    final List<CodingPlatformioEnv> platformioTargets;
    final String? platformioEnv;
    final ValueChanged<String>? onPlatformioEnvChanged;

    /// メニューを開く直前に ini を読み直す。
    final Future<CodingPlatformioProject?> Function()? onPlatformioReload;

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
    int _serialStartTicket = 0;
    String? _startError;
    bool _exited = false;
    _TermSession _session = _TermSession.shell;
    late final Terminal _serialTerminal;
    late final TerminalController _serialController;
    late final FocusNode _serialFocus;
    final GlobalKey<TerminalViewState> _serialViewKey =
    GlobalKey<TerminalViewState>();
    Pty? _serialPty;
    String? _serialError;
    bool _serialExited = false;
    bool _serialStarted = false;
    final GlobalKey _flutterConfigKey = GlobalKey();
    final GlobalKey _targetMenuKey = GlobalKey();
    final GlobalKey _portMenuKey = GlobalKey();

    /// null は自動。PlatformIO にポートを渡さない。
    String? _serialPort;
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
        _serialTerminal = Terminal(maxLines: 10000);
        _serialController = TerminalController(
            pointerInputs: const PointerInputs({PointerInput.tap}),
        );
        _serialFocus = FocusNode(debugLabel: 'codingSerial');
        _serialFocus.addListener(_onSerialFocusChanged);
        _serialTerminal.onOutput = _onSerialOutput;
        _serialTerminal.onResize = _onSerialResize;
        _startShell();
        if (widget.flutterWorkspace) {
            _loadLaunchConfigs();
        }
    }

    @override
    void didUpdateWidget(covariant CodingTerminalPanel oldWidget) {
        super.didUpdateWidget(oldWidget);
        if (oldWidget.workingDirectory != widget.workingDirectory) {
            _serialPort = null;
            _restartShell();
            final resumeSerial = _session == _TermSession.serial;
            _haltSerial();
            _clearView(_serialTerminal, _serialController);
            if (resumeSerial && widget.platformioWorkspace) {
                _startSerial();
            }
        }
        if (oldWidget.platformioWorkspace && !widget.platformioWorkspace) {
            _haltSerial();
            _session = _TermSession.shell;
        } else if (oldWidget.platformioEnv != widget.platformioEnv &&
            _serialPty != null) {
            _haltSerial(note: 'env を変更したためモニタを停止しました');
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
        _serialFocus.removeListener(_onSerialFocusChanged);
        _serialFocus.dispose();
        _killPty();
        _killSerialPty();
        _terminalController.dispose();
        _serialController.dispose();
        super.dispose();
    }

    void _onFocusChanged() {
        if (_focusNode.hasFocus) {
            _ensureInputConnection();
        }
    }

    void _onSerialFocusChanged() {
        if (_serialFocus.hasFocus) {
            _ensureInputConnection();
        }
    }

    bool get _serialVisible => _session == _TermSession.serial;
    Terminal get _activeTerminal => _serialVisible ? _serialTerminal : _terminal;
    TerminalController get _activeController =>
    _serialVisible ? _serialController : _terminalController;
    FocusNode get _activeFocus => _serialVisible ? _serialFocus : _focusNode;
    GlobalKey<TerminalViewState> get _activeViewKey =>
    _serialVisible ? _serialViewKey : _terminalViewKey;
    String? get _activeError => _serialVisible ? _serialError : _startError;

    /// xterm の CustomTextEdit は focus 時に `consumeKeyboardToken` が無いと
    /// TextInput を開かないことがある。明示的に [TerminalViewState.requestKeyboard]
    /// を呼び、日本語 IME 用の接続を確保する。
    void _ensureInputConnection() {
        _activeViewKey.currentState?.requestKeyboard();
    }

    /// [TerminalViewState.renderTerminal] が未レイアウトだと例外になる。
    bool _selectCharacters(Offset globalStart, [Offset? globalEnd]) {
        final state = _activeViewKey.currentState;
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

    void _onSerialOutput(String data) {
        final pty = _serialPty;
        if (pty == null) return;
        pty.write(Uint8List.fromList(utf8.encode(data)));
    }

    void _onSerialResize(int width, int height, int pixelWidth, int pixelHeight) {
        final pty = _serialPty;
        if (pty == null) return;
        if (width <= 0 || height <= 0) return;
        pty.resize(height, width);
    }

    void _killSerialPty() {
        final pty = _serialPty;
        _serialPty = null;
        if (pty == null) return;
        try {
            pty.kill();
        } catch (_) {}
    }

    void _haltSerial({String? note}) {
        _serialStartTicket++;
        final wasRunning = _serialPty != null;
        _killSerialPty();
        if (!wasRunning && !_serialStarted) return;
        if (note != null) {
            _serialTerminal.write('\r\n[$note]\r\n');
        }
        if (!mounted) {
            _serialExited = true;
            return;
        }
        setState(() => _serialExited = true);
    }

    void _showShell() {
        setState(() => _session = _TermSession.shell);
        _ensureExpanded();
        _focusNode.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _ensureInputConnection();
        });
    }

    void _showSerial() {
        setState(() => _session = _TermSession.serial);
        _ensureExpanded();
        if (_serialPty == null || _serialExited) {
            _startSerial();
        }
        _serialFocus.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _ensureInputConnection();
        });
    }

    Future<void> _startSerial() async {
        final ticket = ++_serialStartTicket;
        final cwd = widget.workingDirectory;
        final env = widget.platformioEnv;
        _killSerialPty();
        _serialController.clearSelection();
        if (cwd.trim().isEmpty || env == null) {
            setState(() {
                    _serialStarted = true;
                    _serialExited = true;
                    _serialError = 'シリアルを起動できません（env 未選択）';
            });
            return;
        }
        final pio = await _resolvePio();
        if (!mounted || ticket != _serialStartTicket) return;
        final command = CodingPlatformio.monitorCommand(
            env: env,
            workingDirectory: cwd,
            port: _serialPort,
            pioExecutable: pio,
            operatingSystem: Platform.operatingSystem,
        );
        final launch = command == null
            ? null
            : CodingPlatformio.loginLaunch(
                command: command,
                operatingSystem: Platform.operatingSystem,
                shellExecutable: CodingTerminalShell.executable(),
            );
        if (launch == null) {
            setState(() {
                    _serialStarted = true;
                    _serialExited = true;
                    _serialError = 'シリアルを起動できません（env またはポートが不正です）';
            });
            return;
        }
        try {
            final pty = Pty.start(
                launch.executable,
                arguments: launch.arguments,
                workingDirectory: cwd,
                environment: Platform.environment,
                rows: _serialTerminal.viewHeight > 0 ? _serialTerminal.viewHeight : 24,
                columns: _serialTerminal.viewWidth > 0 ? _serialTerminal.viewWidth : 80,
            );
            _serialPty = pty;
            setState(() {
                    _serialStarted = true;
                    _serialExited = false;
                    _serialError = null;
            });
            pty.output.listen(
                (data) {
                    if (!mounted) return;
                    _serialTerminal.write(utf8.decode(data, allowMalformed: true));
                },
                onError: (Object e) {
                    if (!mounted) return;
                    _serialTerminal.write('\r\n[シリアル出力エラー] $e\r\n');
                },
            );
            pty.exitCode.then((code) {
                    if (!mounted || !identical(_serialPty, pty)) return;
                    setState(() => _serialExited = true);
                    _serialTerminal.write('\r\n[モニタ終了: $code] 再接続でモニタを起動できます。\r\n');
            });
        } catch (e) {
            setState(() {
                    _serialStarted = true;
                    _serialExited = true;
                    _serialError = 'シリアルを起動できませんでした: $e';
            });
        }
    }

    void _restartSerial() {
        setState(() => _session = _TermSession.serial);
        _ensureExpanded();
        _startSerial();
        _serialFocus.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _ensureInputConnection();
        });
    }

    Future<String?> _resolvePio() async {
        try {
            final settings = await getIt<GetConnectionSettings>()();
            return await CodingPioResolver.resolve(settings.pioPath);
        } catch (_) {
            return await CodingPioResolver.resolve(null);
        }
    }

    Future<void> _runPlatformio(CodingPlatformioAction action) async {
        final env = widget.platformioEnv;
        if (env == null) return;
        final pio = await _resolvePio();
        if (!mounted || widget.platformioEnv != env) return;
        final command = switch (action) {
            CodingPlatformioAction.build => CodingPlatformio.buildCommand(
                env,
                pioExecutable: pio,
                operatingSystem: Platform.operatingSystem,
            ),
            CodingPlatformioAction.upload => CodingPlatformio.uploadCommand(
                env,
                port: _serialPort,
                pioExecutable: pio,
                operatingSystem: Platform.operatingSystem,
            ),
        };
        if (command == null) return;
        if (CodingPlatformio.stopsSerialBefore(action)) {
            _haltSerial(note: '書き込みのためモニタを停止しました');
        }
        setState(() => _session = _TermSession.shell);
        _sendTerminalCommand('$command\n');
    }

    bool get _canRunPlatformio =>
    _shellReady &&
    widget.platformioEnv != null &&
    CodingPlatformio.envNameOk(widget.platformioEnv!);

    void _killPty() {
        final pty = _pty;
        _pty = null;
        if (pty == null) return;
        try {
            pty.kill();
        } catch (_) {}
    }

    void _clearView(Terminal terminal, TerminalController controller) {
        terminal.buffer.clear();
        terminal.setCursor(0, 0);
        controller.clearSelection();
        terminal.write('');
    }

    void _clearActiveView() {
        _clearView(_activeTerminal, _activeController);
        if (!_serialVisible) {
            _dragSelectPointer = null;
            _dragSelectOrigin = null;
            _dragSelectActive = false;
        }
    }

    bool get _activeConnected {
        if (_serialVisible) {
            return _serialPty != null && !_serialExited && _serialError == null;
        }
        return _pty != null && !_exited && _startError == null;
    }

    void _disconnectActive() {
        if (_serialVisible) {
            _haltSerial(note: '切断しました。再接続でモニタを起動できます');
            return;
        }
        if (_pty == null) {
            if (!mounted) {
                _exited = true;
                return;
            }
            setState(() => _exited = true);
            return;
        }
        _killPty();
        if (!mounted) {
            _exited = true;
            return;
        }
        setState(() => _exited = true);
        _terminal.write('\r\n[切断しました] 再接続でシェルを起動できます。\r\n');
    }

    void _reconnectActive() {
        if (_serialVisible) {
            _restartSerial();
            return;
        }
        _restartShell(clearView: false);
        _focusNode.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _ensureInputConnection();
        });
    }

    void _pasteActiveToAgent() {
        final bloc = context.read<CodingAssistBloc>();
        final busy = bloc.state.isGenerating || bloc.state.isLlmBusy;
        if (busy) return;
        final text = CodingTerminalShell.agentPaste(
            sourceLabel: _serialVisible ? 'シリアル' : 'ターミナル',
            selectedText: _selectedText(),
            bufferText: _activeTerminal.buffer.getText(),
        );
        if (text == null) return;
        bloc.add(CodingAssistAppendDraftRequested(text));
    }

    void _restartShell({bool clearView = true}) {
        _killPty();
        if (clearView) {
            _clearView(_terminal, _terminalController);
            _dragSelectPointer = null;
            _dragSelectOrigin = null;
            _dragSelectActive = false;
        } else {
            _terminalController.clearSelection();
        }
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
                    if (!mounted || !identical(_pty, pty)) return;
                    setState(() => _exited = true);
                    _terminal.write('\r\n[シェル終了: $code] 再接続でシェルを起動できます。\r\n');
            });
            // ログインシェルのプロファイルが cwd を変える場合があるため明示移動。
            final escaped = cwd.replaceAll("'", "'\\''");
            pty.write(Uint8List.fromList(utf8.encode("cd '$escaped'\n")));
        } catch (e) {
            setState(() => _startError = 'ターミナルを起動できませんでした: $e');
        }
    }

    String? _selectedText() {
        final selection = _activeController.selection;
        if (selection == null) return null;
        final text = _activeTerminal.buffer.getText(selection);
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
        _activeTerminal.paste(text);
        _activeController.clearSelection();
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

    bool get _showFlutterLaunchPicker {
        if (_launchCatalog.parseError) return true;
        final configs = _launchCatalog.configs;
        if (configs.isEmpty) return false;
        if (configs.length > 1) return true;
        return configs.first.name != CodingFlutterLaunchConfig.fallback.name;
    }

    Future<void> _runFlutter() async {
        await _loadLaunchConfigs();
        if (!mounted || !_shellReady) return;
        _sendTerminalCommand('${_selectedConfig().toFlutterRunCommand()}\n');
    }

    void _hotReloadFlutter() {
        if (!_shellReady || !_selectedConfig().supportsHotReload) return;
        _sendTerminalCommand('r');
    }

    void _cleanFlutter() {
        if (!_shellReady) return;
        _sendTerminalCommand('flutter clean\n');
    }

    Future<void> _openFlutterConfigMenu() async {
        await _loadLaunchConfigs();
        if (!mounted) return;
        final configs = _launchCatalog.configs;
        if (configs.isEmpty && !_launchCatalog.parseError) return;
        final button =
        _flutterConfigKey.currentContext?.findRenderObject() as RenderBox?;
        final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
        if (button == null || overlay == null) return;
        final selected = _selectedConfig().name;
        final pick = await showMenu<String>(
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
            items: [
                if (_launchCatalog.parseError)
                const PopupMenuItem<String>(
                    enabled: false,
                    child: Text('launch.json を解析できませんでした'),
                ),
                for (final config in configs)
                CheckedPopupMenuItem<String>(
                    value: config.name,
                    checked: config.name == selected,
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
        );
        if (!mounted || pick == null || pick == _selectedLaunchName) return;
        setState(() => _selectedLaunchName = pick);
    }

    Widget _sessionChip(ColorScheme scheme, String label, _TermSession session) {
        final selected = _session == session;
        return TextButton(
            onPressed: session == _TermSession.shell ? _showShell : _showSerial,
            style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 32),
                foregroundColor: selected ? scheme.primary : scheme.onSurfaceVariant,
                textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            child: Text(label),
        );
    }

    String _buildTargetLabel(List<CodingPlatformioEnv> targets) {
        final selected = widget.platformioEnv;
        for (final env in targets) {
            if (env.name == selected) return env.headerLabel;
        }
        if (targets.isEmpty) return '対象なし';
        return targets.first.headerLabel;
    }

    Future<void> _openBuildTargetMenu() async {
        final reloaded = await widget.onPlatformioReload?.call();
        if (!mounted) return;
        final targets = reloaded?.envs ?? widget.platformioTargets;
        if (targets.isEmpty) return;
        final button =
        _targetMenuKey.currentContext?.findRenderObject() as RenderBox?;
        final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
        if (button == null || overlay == null) return;
        final selected = widget.platformioEnv;
        final pick = await showMenu<String>(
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
            items: [
                for (final env in targets)
                CheckedPopupMenuItem<String>(
                    value: env.name,
                    checked: env.name == selected,
                    child: SizedBox(
                        width: 260,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Text(env.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                if (env.menuDetail.isNotEmpty)
                                Text(
                                    env.menuDetail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                ),
                            ],
                        ),
                    ),
                ),
            ],
        );
        if (!mounted || pick == null || pick == selected) return;
        widget.onPlatformioEnvChanged?.call(pick);
    }

    Future<void> _openPortMenu() async {
        final pio = await _resolvePio();
        if (!mounted) return;
        final ports = await CodingPlatformioDevices.list(pioExecutable: pio);
        if (!mounted) return;
        final button =
        _portMenuKey.currentContext?.findRenderObject() as RenderBox?;
        final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
        if (button == null || overlay == null) return;
        final pick = await showMenu<String>(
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
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
            items: [
                CheckedPopupMenuItem<String>(
                    value: '',
                    checked: _serialPort == null,
                    child: const SizedBox(width: 300, child: Text('自動')),
                ),
                if (ports.isEmpty)
                const PopupMenuItem<String>(
                    enabled: false,
                    child: Text('ポートが見つかりません'),
                )
                else
                for (final port in ports)
                CheckedPopupMenuItem<String>(
                    value: port.port,
                    checked: port.port == _serialPort,
                    child: SizedBox(
                        width: 300,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Text(
                                    port.port,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                ),
                                if (port.menuDetail.isNotEmpty)
                                Text(
                                    port.menuDetail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                ),
                            ],
                        ),
                    ),
                ),
            ],
        );
        if (!mounted || pick == null) return;
        final next = pick.isEmpty ? null : pick;
        if (next == _serialPort) return;
        final resume =
        _session == _TermSession.serial && widget.platformioWorkspace;
        setState(() => _serialPort = next);
        if (resume) {
            _startSerial();
            return;
        }
        if (_serialPty != null) {
            _haltSerial(note: 'ポートを変更したためモニタを停止しました');
        }
    }

    Widget _portButton(ColorScheme scheme) {
        final label = _serialPort ?? '自動';
        return Tooltip(
            message: _serialPort == null
                ? 'ポート: 自動（PlatformIO が選ぶ）'
                : 'ポート: $_serialPort',
            child: TextButton(
                key: _portMenuKey,
                onPressed: _openPortMenu,
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    foregroundColor: scheme.onSurface,
                    textStyle: const TextStyle(fontSize: 11),
                ),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ),
        );
    }

    Widget _buildTargetButton(ColorScheme scheme) {
        final label = _buildTargetLabel(widget.platformioTargets);
        final enabled = widget.platformioTargets.isNotEmpty;
        return Tooltip(
            message: 'ビルド対象（platformio.ini）',
            child: TextButton(
                key: _targetMenuKey,
                onPressed: enabled ? _openBuildTargetMenu : null,
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    foregroundColor: scheme.onSurface,
                    textStyle: const TextStyle(fontSize: 11),
                ),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ),
        );
    }

    Widget _flutterLaunchButton(ColorScheme scheme) {
        final label = _selectedConfig().name;
        return Tooltip(
            message: _launchCatalog.parseError
                ? 'launch.json を解析できませんでした'
                : '実行構成（launch.json）',
            child: TextButton(
                key: _flutterConfigKey,
                onPressed: _openFlutterConfigMenu,
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    foregroundColor: scheme.onSurface,
                    textStyle: const TextStyle(fontSize: 11),
                ),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ),
        );
    }

    Widget _headerIconButton({
            required String tooltip,
            required VoidCallback? onPressed,
            required IconData icon,
    }) {
        return IconButton(
            tooltip: tooltip,
            onPressed: onPressed,
            icon: Icon(icon, size: 16),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
                                                        // const Text(
                                                        //     'ターミナル',
                                                        //     style: TextStyle(
                                                        //         fontSize: 12,
                                                        //         fontWeight: FontWeight.w600,
                                                        //     ),
                                                        // ),
                                                        // const SizedBox(width: 8),
                                                        // Expanded(
                                                        //     child: Text(
                                                        //         widget.workingDirectory,
                                                        //         maxLines: 1,
                                                        //         overflow: TextOverflow.ellipsis,
                                                        //         style: TextStyle(
                                                        //             fontSize: 11,
                                                        //             color: scheme.onSurfaceVariant,
                                                        //             fontFamily: 'monospace',
                                                        //         ),
                                                        //     ),
                                                        // ),
                                                    ],
                                                ),
                                            ),
                                        ),
                                    ),
                                    if (widget.platformioWorkspace) ...[
                                        _sessionChip(scheme, 'シェル', _TermSession.shell),
                                        _sessionChip(scheme, 'シリアル', _TermSession.serial),
                                        _buildTargetButton(scheme),
                                        _portButton(scheme),
                                        IconButton(
                                            tooltip: 'ビルド（pio run）',
                                            onPressed: _canRunPlatformio
                                                ? () => _runPlatformio(CodingPlatformioAction.build)
                                                : null,
                                            icon: const Icon(Icons.build, size: 16),
                                            visualDensity: VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                                minWidth: 32,
                                                minHeight: 32,
                                            ),
                                        ),
                                        IconButton(
                                            tooltip: '書き込み（pio run -t upload）',
                                            onPressed: _canRunPlatformio
                                                ? () => _runPlatformio(CodingPlatformioAction.upload)
                                                : null,
                                            icon: const Icon(Icons.upload, size: 16),
                                            visualDensity: VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                                minWidth: 32,
                                                minHeight: 32,
                                            ),
                                        ),
                                    ],
                                    if (widget.flutterWorkspace) ...[
                                        if (_showFlutterLaunchPicker)
                                        _flutterLaunchButton(scheme),
                                        _headerIconButton(
                                            tooltip: 'Run · ${_selectedConfig().name}',
                                            onPressed: _shellReady ? _runFlutter : null,
                                            icon: Icons.play_arrow,
                                        ),
                                        _headerIconButton(
                                            tooltip: _selectedConfig().supportsHotReload
                                                ? 'Hot reload'
                                                : 'Hot reload（release では使えません）',
                                            onPressed: _shellReady &&
                                                _selectedConfig().supportsHotReload
                                                ? _hotReloadFlutter
                                                : null,
                                            icon: Icons.bolt,
                                        ),
                                        _headerIconButton(
                                            tooltip: 'flutter clean',
                                            onPressed: _shellReady ? _cleanFlutter : null,
                                            icon: Icons.cleaning_services,
                                        ),
                                    ],
                                    // TerminalView 全体を setState しないよう、コピーボタンだけ購読する。
                                    ListenableBuilder(
                                        listenable: _activeController,
                                        builder: (context, _) {
                                            if (_activeController.selection == null) {
                                                return const SizedBox.shrink();
                                            }
                                            return _headerIconButton(
                                                tooltip: '選択範囲をコピー',
                                                onPressed: () async {
                                                    await _copySelection();
                                                },
                                                icon: Icons.copy,
                                            );
                                        },
                                    ),
                                    BlocSelector<CodingAssistBloc, CodingAssistState, bool>(
                                        selector: (state) =>
                                        !state.isGenerating && !state.isLlmBusy,
                                        builder: (context, canPaste) {
                                            return _headerIconButton(
                                                tooltip: 'Agent部に貼り付け（選択中はその範囲、無ければ表示全体）',
                                                onPressed: canPaste ? _pasteActiveToAgent : null,
                                                icon: Icons.content_paste_go,
                                            );
                                        },
                                    ),
                                    _headerIconButton(
                                        tooltip: _serialVisible ? 'シリアルの表示をクリア' : 'ターミナルの表示をクリア',
                                        onPressed: _clearActiveView,
                                        icon: Icons.clear_all,
                                    ),
                                    if (_activeConnected)
                                    _headerIconButton(
                                        tooltip: _serialVisible ? 'シリアルを切断' : 'シェルを切断',
                                        onPressed: _disconnectActive,
                                        icon: Icons.link_off,
                                    )
                                    else
                                    _headerIconButton(
                                        tooltip: _serialVisible ? 'シリアルを再接続' : 'シェルを再接続',
                                        onPressed: _reconnectActive,
                                        icon: Icons.refresh,
                                    ),
                                ],
                            ),
                        ),
                        if (!widget.collapsed)
                        Expanded(
                            child: ColoredBox(
                                color: AppColors.of(context).terminalBackground,
                                child: _activeError != null
                                    ? Center(
                                        child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Text(
                                                _activeError!,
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
                                            _activeTerminal,
                                            key: _activeViewKey,
                                            controller: _activeController,
                                            focusNode: _activeFocus,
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
