import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../drive/domain/drive_system_folders.dart';
import '../domain/coding_local_rag.dart';

/// 上流メモの端末内保存（`LMCode/coding_assist/memos/`）。
final class CodingLocalRagStore {
  CodingLocalRagStore({String? rootPathOverride})
    : _rootPathOverride = rootPathOverride;

  final String? _rootPathOverride;

  Future<Directory> _ensureMemosDir() async {
    final root = await _ensureCodingAssistRoot();
    final dir = Directory(p.join(root.path, 'memos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _ensureCodingAssistRoot() async {
    final String rootPath;
    final override = _rootPathOverride?.trim();
    if (override != null && override.isNotEmpty) {
      rootPath = p.join(override, DriveSystemFolders.codingAssist);
    } else {
      final home =
          (Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'])
              ?.trim();
      final base = (home == null || home.isEmpty)
          ? Directory.systemTemp.path
          : p.join(home, 'Documents');
      rootPath = p.join(base, 'LMCode', DriveSystemFolders.codingAssist);
    }
    final root = Directory(rootPath);
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    return root;
  }

  File _memoFile(Directory memosDir, String workspaceRoot) {
    final key = _workspaceKey(workspaceRoot);
    return File(p.join(memosDir.path, '$key.json'));
  }

  String _workspaceKey(String workspaceRoot) {
    final norm = p.normalize(workspaceRoot.trim()).replaceAll('\\', '/');
    // パスをファイル名に使える短いハッシュ相当へ。
    final bytes = utf8.encode(norm);
    var hash = 0;
    for (final b in bytes) {
      hash = (hash * 31 + b) & 0x7fffffff;
    }
    final leaf = p.basename(norm).replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final leafSafe = leaf.isEmpty ? 'ws' : leaf;
    return '${leafSafe}_$hash';
  }

  Future<List<CodingUpstreamMemo>> loadMemos(String workspaceRoot) async {
    final dir = await _ensureMemosDir();
    final file = _memoFile(dir, workspaceRoot);
    if (!await file.exists()) return const [];
    return codingUpstreamMemosFromJson(await file.readAsString());
  }

  Future<List<CodingUpstreamMemo>> saveMemo({
    required String workspaceRoot,
    required String title,
    required String body,
    String? id,
  }) async {
    final t = title.trim();
    final b = body.trim();
    if (t.isEmpty) {
      throw ArgumentError('title が空です');
    }
    if (b.isEmpty) {
      throw ArgumentError('body が空です');
    }
    final dir = await _ensureMemosDir();
    final file = _memoFile(dir, workspaceRoot);
    final current = await loadMemos(workspaceRoot);
    final now = DateTime.now().millisecondsSinceEpoch;
    final memoId =
        (id?.trim().isNotEmpty ?? false)
        ? id!.trim()
        : 'm$now';
    final next = <CodingUpstreamMemo>[
      for (final m in current)
        if (m.id != memoId) m,
      CodingUpstreamMemo(
        id: memoId,
        title: t,
        body: b,
        updatedAtMs: now,
      ),
    ]..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    // 上限で古いものを落とす。
    final capped = next.take(80).toList();
    await file.writeAsString(codingUpstreamMemosToJson(capped));
    return capped;
  }
}

/// WS 内の md／README からローカル索引チャンクを作る。
final class CodingLocalRagIndexer {
  CodingLocalRagIndexer({
    required this.workspaceRoot,
    this.maxFiles = 40,
    this.maxFileChars = 24000,
  });

  final String workspaceRoot;
  final int maxFiles;
  final int maxFileChars;

  static final _md = RegExp(r'\.(md|mdc|txt)$', caseSensitive: false);
  static final _skipDir = RegExp(
    r'(^|/)(\.git|build|\.dart_tool|node_modules|\.idea|Pods|DerivedData)(/|$)',
  );

  Future<List<CodingLocalRagChunk>> build(List<String> relativeFiles) async {
    final candidates = relativeFiles
        .map((e) => e.replaceAll('\\', '/'))
        .where((path) {
          if (_skipDir.hasMatch(path)) return false;
          final name = p.basename(path).toLowerCase();
          if (name == 'readme' || name.startsWith('readme.')) return true;
          return _md.hasMatch(path);
        })
        .toList();

    // 実装マップ → README → その他。
    int rank(String path) {
      final lower = path.toLowerCase();
      if (lower.contains('.agent/map')) return 0;
      if (lower == 'agents.md' || lower.endsWith('/agents.md')) return 1;
      if (p.basename(lower).startsWith('readme')) return 2;
      return 3;
    }

    candidates.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      return a.compareTo(b);
    });

    final out = <CodingLocalRagChunk>[];
    var files = 0;
    for (final rel in candidates) {
      if (files >= maxFiles) break;
      final file = File(p.join(workspaceRoot, rel));
      if (!await file.exists()) continue;
      try {
        var text = await file.readAsString();
        if (text.trim().isEmpty) continue;
        if (text.length > maxFileChars) {
          text = text.substring(0, maxFileChars);
        }
        out.addAll(codingSplitLocalRagText(path: rel, text: text));
        files++;
      } catch (_) {
        // バイナリ等は無視。
      }
    }
    return out;
  }
}
