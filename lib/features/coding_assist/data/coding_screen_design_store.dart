import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/coding_screen_design.dart';

/// 送信前の画面設計フォルダの状態（S16 設計 §5）。
final class CodingScreenDesignSnapshot {
  const CodingScreenDesignSnapshot({
    required this.listText,
    required this.list,
    required this.screens,
    required this.nextId,
    required this.listBroken,
  });

  /// `画面一覧.md` の本文。無ければ null。
  final String? listText;
  final CodingScreenListParse list;

  /// 判定に使う画面。一覧が壊れているときは、ファイル名から拾った画面。
  final List<CodingScreenEntry> screens;

  /// 新規のときの ID。上限（S99）を超えるときは null。
  final String? nextId;
  final bool listBroken;
}

/// 保存の要求。
final class CodingScreenDesignSaveRequest {
  const CodingScreenDesignSaveRequest({
    required this.id,
    required this.isNew,
    required this.name,
    required this.role,
    required this.designFile,
    required this.fileContent,
    required this.transitions,
    this.rebuildList = false,
    this.unsavedPaths = const {},
  });

  final String id;
  final bool isNew;
  final String name;
  final String role;

  /// `S03_ホーム.md`（画面設計フォルダ内）。
  final String designFile;
  final String fileContent;
  final List<CodingScreenTransition> transitions;

  /// 壊れた一覧の表を作り直してよい。
  final bool rebuildList;

  /// 未保存タブがあるワークスペース相対パス。
  final Set<String> unsavedPaths;
}

/// 保存の結果。
final class CodingScreenDesignSaveResult {
  const CodingScreenDesignSaveResult({
    required this.ok,
    this.error,
    this.needsListRebuild = false,
    this.savedPaths = const [],
    this.changes = const [],
    this.warnings = const [],
  });

  final bool ok;
  final String? error;

  /// 一覧の表が壊れていて、人の確認が要る。
  final bool needsListRebuild;
  final List<String> savedPaths;
  final List<String> changes;
  final List<String> warnings;
}

typedef CodingScreenDesignWrite =
    Future<void> Function(String path, String content);

/// 画面設計フォルダの読み書き。モデルは触らず、アプリだけが書く。
class CodingScreenDesignStore {
  CodingScreenDesignStore(this.workspaceRoot, {CodingScreenDesignWrite? write})
    : _write = write ?? _defaultWrite;

  final String workspaceRoot;
  final CodingScreenDesignWrite _write;

  static Future<void> _defaultWrite(String path, String content) async {
    await File(path).writeAsString(content, flush: true);
  }

  String _abs(String relative) =>
      p.joinAll([workspaceRoot, ...relative.split('/')]);

  Future<String?> _readOrNull(String relative) async {
    final file = File(_abs(relative));
    if (!await file.exists()) return null;
    try {
      return await file.readAsString();
    } on FileSystemException {
      return null;
    }
  }

  Future<List<String>> _designFileNames() async {
    final dir = Directory(_abs(codingScreenDesignDir));
    if (!await dir.exists()) return const [];
    final names = <String>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) names.add(p.basename(entity.path));
      }
    } on FileSystemException {
      return const [];
    }
    names.sort();
    return names;
  }

  /// 送信前に読む。ファイルは作らない。
  Future<CodingScreenDesignSnapshot> load() async {
    final listText = await _readOrNull(codingScreenListPath);
    final list = codingParseScreenList(listText);
    final scan = codingScreensFromFileNames(await _designFileNames());
    final screens = list.broken ? scan : list.screens;
    final ids = <String>{
      for (final s in list.screens) s.id,
      for (final s in scan) s.id,
    };
    return CodingScreenDesignSnapshot(
      listText: listText,
      list: list,
      screens: screens,
      nextId: codingNextScreenId(ids),
      listBroken: list.broken,
    );
  }

  /// 修正対象の画面ファイルのファイル名。
  ///
  /// 一覧の設計リンクを優先し、無ければ `ID_` で始まる既存ファイル、無ければ画面名から作る。
  Future<String> designFileFor({
    required String id,
    required String name,
    CodingScreenEntry? entry,
  }) async {
    final linked = entry?.designFile;
    if (linked != null && linked.trim().isNotEmpty) return linked;
    for (final file in await _designFileNames()) {
      if (file.startsWith('${id}_') && file.endsWith('.md')) return file;
    }
    return codingScreenDesignFileName(id, name);
  }

  Future<String?> readDesign(String fileName) =>
      _readOrNull('$codingScreenDesignDir/$fileName');

  /// 保存する。画面ファイルと一覧は一つの操作で、片方だけ成功させない。
  ///
  /// 前処理のスナップショットは使わず、ここで読み直して規則を当てる。
  Future<CodingScreenDesignSaveResult> save(
    CodingScreenDesignSaveRequest request,
  ) async {
    final designPath = '$codingScreenDesignDir/${request.designFile}';
    final unsaved = {
      for (final path in request.unsavedPaths) path.replaceAll('\\', '/'),
    };
    // 1 読み直し
    final oldList = await _readOrNull(codingScreenListPath);
    final oldDesign = await _readOrNull(designPath);

    // 2 検査
    for (final path in [designPath, codingScreenListPath]) {
      if (unsaved.contains(path)) {
        return CodingScreenDesignSaveResult(
          ok: false,
          error: '$path を開いている未保存のタブがあります。保存または閉じてから、もう一度試してください',
        );
      }
    }
    final parse = codingParseScreenList(oldList);
    if (parse.broken && !request.rebuildList) {
      return const CodingScreenDesignSaveResult(
        ok: false,
        needsListRebuild: true,
        error: '画面一覧.md の表を読めません。作り直して保存するか、手で直してください',
      );
    }
    final scan = codingScreensFromFileNames(await _designFileNames());
    if (request.isNew) {
      if (oldDesign != null) {
        return CodingScreenDesignSaveResult(
          ok: false,
          error: '$designPath が既にあります。上書きしません（画面ID の衝突）',
        );
      }
      final existsInList = parse.screenById(request.id) != null;
      final existsAsFile = scan.any((s) => s.id == request.id);
      if (existsInList || existsAsFile) {
        return CodingScreenDesignSaveResult(
          ok: false,
          error: '${request.id} は既にあります。上書きしません（画面ID の衝突）。もう一度送信してください',
        );
      }
    }

    // 3 一覧の新しい本文
    final update = codingUpdateScreenList(
      currentText: oldList,
      id: request.id,
      name: request.name,
      role: request.role,
      designFile: request.designFile,
      transitions: request.transitions,
      rebuild: request.rebuildList,
      fallbackScreens: scan,
    );

    // 4 元の状態を保持
    final createdDirs = <String>[];
    for (final dir in const ['document', codingScreenDesignDir]) {
      if (!await Directory(_abs(dir)).exists()) createdDirs.add(dir);
    }

    Future<void> removeCreatedDirs() async {
      for (final dir in createdDirs.reversed) {
        final directory = Directory(_abs(dir));
        try {
          if (await directory.exists() && await directory.list().isEmpty) {
            await directory.delete();
          }
        } on FileSystemException {
          // 空でなければ残す。
        }
      }
    }

    // 5 書く
    try {
      await Directory(_abs(codingScreenDesignDir)).create(recursive: true);
      await _write(_abs(designPath), request.fileContent);
    } on Object catch (e) {
      await removeCreatedDirs();
      return CodingScreenDesignSaveResult(
        ok: false,
        error: '画面ファイルを書けませんでした: $e',
      );
    }
    try {
      await _write(_abs(codingScreenListPath), update.text);
    } on Object catch (e) {
      // 6 ①を元へ戻す
      String? rollbackError;
      try {
        if (oldDesign == null) {
          final file = File(_abs(designPath));
          if (await file.exists()) await file.delete();
        } else {
          await File(_abs(designPath)).writeAsString(oldDesign, flush: true);
        }
        await removeCreatedDirs();
      } on Object catch (r) {
        rollbackError = '$r';
      }
      final tail = rollbackError == null
          ? '画面ファイルは元へ戻しました'
          : '画面ファイルを元へ戻せませんでした（$designPath を確認してください）: $rollbackError';
      return CodingScreenDesignSaveResult(
        ok: false,
        error: '画面一覧を書けませんでした: $e。$tail',
      );
    }
    return CodingScreenDesignSaveResult(
      ok: true,
      savedPaths: [designPath, codingScreenListPath],
      changes: update.changes,
      warnings: update.warnings,
    );
  }
}
