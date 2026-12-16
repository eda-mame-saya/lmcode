import 'dart:io';

import 'package:path/path.dart' as p;

import 'coding_text_file.dart';

/// 未保存エディタの退避（コーディング／小説とも）。
///
/// ワークスペース直下の [.directoryName] に、元ファイルと同じ相対パスで書く。
/// ディレクトリとファイルは OS の隠し属性にする。
abstract final class CodingUnsavedBackup {
  static const directoryName = '.lmcode-unsaved';

  /// 編集中に繰り返す間隔。タブを閉じる等、バッファを手放す直前は待たずに書く。
  static const interval = Duration(minutes: 1);

  /// `.git/info/exclude` に足す行。プロジェクトの `.gitignore` は変えない。
  static const gitExcludeLine = '.lmcode-unsaved/';

  static final _hiddenDirs = <String>{};
  static final _gitExcludeChecked = <String>{};

  /// 退避ファイルの絶対パス。`..` や絶対パスは null。
  static String? filePath({
    required String workspaceRoot,
    required String innerRelative,
  }) {
    final root = workspaceRoot.trim();
    if (root.isEmpty) return null;
    final rel = innerRelative.replaceAll('\\', '/').trim();
    if (rel.isEmpty || rel.startsWith('/')) return null;
    final parts = rel.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      return null;
    }
    return p.normalize(p.join(root, directoryName, p.joinAll(parts)));
  }

  static Future<void> write({
    required String workspaceRoot,
    required String innerRelative,
    required String content,
  }) async {
    final path = filePath(
      workspaceRoot: workspaceRoot,
      innerRelative: innerRelative,
    );
    if (path == null) return;
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
    final dir = p.normalize(p.join(workspaceRoot, directoryName));
    if (_hiddenDirs.add(dir)) {
      await CodingHiddenAttribute.apply(dir);
    }
    await CodingHiddenAttribute.apply(file.path);
    await _ensureGitExclude(workspaceRoot);
  }

  static Future<String?> read({
    required String workspaceRoot,
    required String innerRelative,
  }) async {
    final path = filePath(
      workspaceRoot: workspaceRoot,
      innerRelative: innerRelative,
    );
    if (path == null) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    return CodingTextFile.read(file);
  }

  static Future<void> delete({
    required String workspaceRoot,
    required String innerRelative,
  }) async {
    final path = filePath(
      workspaceRoot: workspaceRoot,
      innerRelative: innerRelative,
    );
    if (path == null) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
    final dir = Directory(path);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await _pruneEmpty(workspaceRoot);
  }

  /// 名前変更に合わせて退避を移す。無いときは何もしない。
  static Future<void> move({
    required String workspaceRoot,
    required String fromInner,
    required String toInner,
  }) async {
    final from = filePath(
      workspaceRoot: workspaceRoot,
      innerRelative: fromInner,
    );
    final to = filePath(workspaceRoot: workspaceRoot, innerRelative: toInner);
    if (from == null || to == null || from == to) return;
    final fromFile = File(from);
    final fromDir = Directory(from);
    final hasFile = await fromFile.exists();
    final hasDir = await fromDir.exists();
    if (!hasFile && !hasDir) return;
    final toFile = File(to);
    final toDir = Directory(to);
    if (await toFile.exists()) await toFile.delete();
    if (await toDir.exists()) await toDir.delete(recursive: true);
    await toFile.parent.create(recursive: true);
    if (hasFile) {
      await fromFile.rename(to);
    } else {
      await fromDir.rename(to);
    }
    await CodingHiddenAttribute.apply(to);
    await _pruneEmpty(workspaceRoot);
  }

  static Future<List<CodingUnsavedBackupHit>> list(String workspaceRoot) async {
    final root = Directory(p.join(workspaceRoot, directoryName));
    if (!await root.exists()) return const [];
    final hits = <CodingUnsavedBackupHit>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p
          .relative(entity.path, from: root.path)
          .replaceAll('\\', '/');
      if (rel.isEmpty || rel.startsWith('..')) continue;
      try {
        hits.add(
          CodingUnsavedBackupHit(
            innerRelative: rel,
            content: await CodingTextFile.read(entity),
          ),
        );
      } catch (_) {}
    }
    hits.sort((a, b) => a.innerRelative.compareTo(b.innerRelative));
    return hits;
  }

  static Future<void> _ensureGitExclude(String workspaceRoot) async {
    final key = p.normalize(workspaceRoot);
    if (_gitExcludeChecked.contains(key)) return;
    try {
      final result = await Process.run('git', [
        'rev-parse',
        '--git-path',
        'info/exclude',
      ], workingDirectory: workspaceRoot);
      if (result.exitCode != 0) {
        _gitExcludeChecked.add(key);
        return;
      }
      final raw = result.stdout.toString().trim();
      if (raw.isEmpty) {
        _gitExcludeChecked.add(key);
        return;
      }
      final excludePath = p.isAbsolute(raw)
          ? raw
          : p.normalize(p.join(workspaceRoot, raw));
      final file = File(excludePath);
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      final existing = await file.exists() ? await file.readAsString() : '';
      final hasLine = existing
          .split('\n')
          .any((line) => line.trim() == gitExcludeLine);
      if (!hasLine) {
        final next = existing.isEmpty || existing.endsWith('\n')
            ? '$existing$gitExcludeLine\n'
            : '$existing\n$gitExcludeLine\n';
        await file.writeAsString(next, flush: true);
      }
      _gitExcludeChecked.add(key);
    } catch (_) {}
  }

  static Future<void> _pruneEmpty(String workspaceRoot) async {
    final root = Directory(p.join(workspaceRoot, directoryName));
    if (!await root.exists()) return;
    await _pruneDir(root);
    if (!await root.exists()) {
      _hiddenDirs.remove(p.normalize(root.path));
    }
  }

  static Future<void> _pruneDir(Directory dir) async {
    final children = await dir.list(followLinks: false).toList();
    for (final child in children) {
      if (child is Directory) await _pruneDir(child);
    }
    if (await dir.list(followLinks: false).isEmpty) {
      await dir.delete();
    }
  }
}

/// 退避1件。パスはワークスペース内の相対パス。
final class CodingUnsavedBackupHit {
  const CodingUnsavedBackupHit({
    required this.innerRelative,
    required this.content,
  });

  final String innerRelative;
  final String content;
}

/// OS の隠し属性。失敗しても退避そのものは残す。
abstract final class CodingHiddenAttribute {
  static Future<void> apply(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('chflags', ['hidden', path]);
      } else if (Platform.isWindows) {
        await Process.run('attrib', ['+H', path]);
      }
    } catch (_) {}
  }
}
