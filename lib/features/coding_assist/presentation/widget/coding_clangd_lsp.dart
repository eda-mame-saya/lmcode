import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:re_editor/re_editor.dart';

import '../../data/coding_clangd_resolver.dart';
import '../../data/coding_platformio_compiledb.dart';
import '../../data/dart_analysis_server_client.dart';
import '../../domain/coding_platformio.dart';
import 'coding_dart_completion.dart';

/// PlatformIO ワークスペースの clangd。候補ポップアップだけを橋渡しする。
class CodingClangdLspController extends ChangeNotifier
    implements CodingLspCompletionSource {
  DartAnalysisServerClient? _client;
  Process? _compiledb;
  String? _status;
  String? _root;
  String? _env;
  String? _pioExecutable;
  CodingPlatformioProject? _project;
  bool _starting = false;
  bool _disposed = false;
  int _ticket = 0;
  final _docVersions = <String, int>{};
  final _openUris = <String>{};

  @override
  final Map<String, CodeAutocompleteEditingValue> cache = {};

  @override
  final Set<String> emptyKeys = {};

  String? get statusMessage => _status;
  @override
  bool get isReady => _client?.isRunning == true;
  String? get attachedRoot => _root;
  String? get env => _env;
  String? get pioExecutable => _pioExecutable;
  CodingPlatformioProject? get project => _project;

  Future<void> attachWorkspace({
    required String workspaceRoot,
    String? pioExecutable,
  }) async {
    final root = workspaceRoot.trim();
    final pio = _blankPio(pioExecutable);
    if (root.isEmpty) {
      await detach();
      return;
    }
    if (_root == root && _pioExecutable == pio && (_starting || isReady)) {
      return;
    }
    final ticket = ++_ticket;
    _root = root;
    _pioExecutable = pio;
    _project = null;
    _env = null;
    _starting = true;
    await _stopClient();
    await _stopCompiledb();
    if (!_current(ticket)) return;

    _setStatus('clangd: platformio.ini を確認中…');
    String text;
    try {
      text = await File(
        p.join(root, CodingPlatformio.iniFileName),
      ).readAsString();
    } catch (e) {
      if (!_current(ticket)) return;
      _starting = false;
      _project = CodingPlatformioProject.empty;
      _setStatus('clangd: platformio.ini を読めません');
      return;
    }
    if (!_current(ticket)) return;
    final project = CodingPlatformio.parse(text);
    _project = project;
    _env = project.initialEnv;
    if (!project.hasEnv || _env == null) {
      _starting = false;
      _setStatus('clangd: platformio.ini の env を解析できません');
      return;
    }
    notifyListeners();
    await _bringUp(root: root, env: _env!, ticket: ticket);
  }

  /// ini を読み直す。選んでいる env が残っていれば clangd は起動し直さない。
  Future<CodingPlatformioProject?> reloadIni() async {
    final root = _root;
    if (root == null || _disposed) return _project;
    String text;
    try {
      text = await File(
        p.join(root, CodingPlatformio.iniFileName),
      ).readAsString();
    } catch (_) {
      return _project;
    }
    if (_disposed || _root != root) return _project;
    final project = CodingPlatformio.parse(text);
    final previous = _env;
    _project = project;
    if (!project.hasEnv || project.initialEnv == null) {
      _env = null;
      _setStatus('clangd: platformio.ini の env を解析できません');
      return project;
    }
    if (previous != null && project.containsEnv(previous)) {
      _env = previous;
      notifyListeners();
      return project;
    }
    final next = project.initialEnv!;
    _env = next;
    notifyListeners();
    final ticket = ++_ticket;
    await _bringUp(root: root, env: next, ticket: ticket);
    return project;
  }

  Future<void> selectEnv(String next) async {
    final root = _root;
    final project = _project;
    if (root == null || project == null) return;
    if (!project.containsEnv(next) || !CodingPlatformio.envNameOk(next)) {
      return;
    }
    if (_env == next && (_starting || isReady)) return;
    final ticket = ++_ticket;
    _env = next;
    _setStatus('clangd: 環境を切り替え中…');
    await _bringUp(root: root, env: next, ticket: ticket);
  }

  Future<void> detach() async {
    _ticket++;
    _root = null;
    _env = null;
    _pioExecutable = null;
    _project = null;
    _starting = false;
    cache.clear();
    emptyKeys.clear();
    _docVersions.clear();
    _openUris.clear();
    await _stopClient();
    await _stopCompiledb();
    _setStatus(null);
  }

  Future<void> _bringUp({
    required String root,
    required String env,
    required int ticket,
  }) async {
    _starting = true;
    await _stopClient();
    await _stopCompiledb();
    if (!_current(ticket)) return;
    cache.clear();
    emptyKeys.clear();
    _docVersions.clear();
    _openUris.clear();

    var compiledbFailed = false;
    try {
      if (await CodingPlatformioCompiledb.isStale(root)) {
        if (!_current(ticket)) return;
        _setStatus('clangd: コンパイル情報を生成中…');
        final process = await CodingPlatformioCompiledb.start(
          workspaceRoot: root,
          env: env,
          pioExecutable: _pioExecutable,
        );
        if (!_current(ticket)) {
          process?.kill();
          return;
        }
        if (process == null) {
          compiledbFailed = true;
        } else {
          _compiledb = process;
          final code = await process.exitCode;
          if (identical(_compiledb, process)) _compiledb = null;
          if (!_current(ticket)) return;
          if (code != 0) compiledbFailed = true;
        }
      }
    } catch (_) {
      compiledbFailed = true;
    }
    if (!_current(ticket)) return;

    final clangd = await CodingClangdResolver.resolve();
    if (!_current(ticket)) return;
    if (clangd == null) {
      _starting = false;
      _setStatus('clangd: 未検出（PATH の clangd）');
      return;
    }

    final home =
        Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '';
    final driver = home.trim().isEmpty
        ? ''
        : CodingPlatformio.queryDriverGlob(home);
    final client = DartAnalysisServerClient();
    try {
      await client.start(
        executable: clangd,
        arguments: [
          if (driver.isNotEmpty) '--query-driver=$driver',
          '--background-index',
        ],
        workspaceRoot: root,
        snippetSupport: true,
        initializeTimeout: const Duration(seconds: 60),
      );
      if (!_current(ticket)) {
        await client.stop();
        return;
      }
      _client = client;
      _starting = false;
      final notes = [
        if (compiledbFailed) 'コンパイル情報の生成に失敗',
        if (driver.isEmpty) 'query-driver なし',
      ];
      final suffix = notes.isEmpty ? '' : '（${notes.join('・')}）';
      _setStatus('clangd: 準備完了$suffix');
    } catch (e) {
      await client.stop();
      if (!_current(ticket)) return;
      _client = null;
      _starting = false;
      _setStatus('clangd: 起動失敗（$e）');
    }
  }

  bool _current(int ticket) => !_disposed && ticket == _ticket;

  static String? _blankPio(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> syncDocument({
    required String absolutePath,
    required String content,
  }) async {
    final client = _client;
    if (client == null || !client.isRunning) return;
    final languageId = CodingPlatformio.languageIdForPath(absolutePath);
    if (languageId == null) return;
    final uri = CodingDartLspController.fileUriFor(absolutePath);
    final next = (_docVersions[uri] ?? 0) + 1;
    _docVersions[uri] = next;
    try {
      if (_openUris.contains(uri)) {
        await client.didChange(uri: uri, text: content, version: next);
      } else {
        await client.didOpen(
          uri: uri,
          text: content,
          version: next,
          languageId: languageId,
        );
        _openUris.add(uri);
      }
    } catch (_) {}
  }

  @override
  Future<List<DartLspCompletionItem>> requestCompletion({
    required String absolutePath,
    required String content,
    required int line,
    required int character,
  }) async {
    final client = _client;
    if (client == null || !client.isRunning) return const [];
    await syncDocument(absolutePath: absolutePath, content: content);
    try {
      return await client.completion(
        uri: CodingDartLspController.fileUriFor(absolutePath),
        line: line,
        character: character,
      );
    } catch (_) {
      return const [];
    }
  }

  Future<void> _stopClient() async {
    final client = _client;
    _client = null;
    if (client != null) await client.stop();
  }

  Future<void> _stopCompiledb() async {
    final process = _compiledb;
    _compiledb = null;
    if (process == null) return;
    process.kill();
  }

  void _setStatus(String? value) {
    if (_disposed) return;
    if (_status == value) return;
    _status = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // ignore: discarded_futures
    detach();
    super.dispose();
  }
}
