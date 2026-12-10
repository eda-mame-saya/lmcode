import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../drive/domain/drive_system_folders.dart';
import '../domain/log_cloudwatch_ingest.dart';
import '../domain/log_investigate_models.dart';
import 'log_pack_database.dart';

/// `LMCode/log_investigate/` の読み書き。
final class LogInvestigateStore {
  LogInvestigateStore({
    String? rootPathOverride,
    LogCloudWatchIngest ingest = const LogCloudWatchIngest(),
  }) : _rootPathOverride = rootPathOverride,
       _ingest = ingest;

  final String? _rootPathOverride;
  final LogCloudWatchIngest _ingest;
  final Map<String, LogPackDatabase> _openDbs = {};

  Future<Directory> ensureRoot() async {
    final rootPath = await _rootPath();
    final root = Directory(rootPath);
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    for (final name in ['packs', 'queries', 'threads']) {
      final d = Directory(p.join(root.path, name));
      if (!await d.exists()) {
        await d.create(recursive: true);
      }
    }
    return root;
  }

  Future<String> _rootPath() async {
    final override = _rootPathOverride?.trim();
    if (override != null && override.isNotEmpty) {
      return p.join(override, DriveSystemFolders.logInvestigate);
    }
    final home =
        (Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'])
            ?.trim();
    final base = (home == null || home.isEmpty)
        ? Directory.systemTemp.path
        : p.join(home, 'Documents');
    return p.join(base, 'LMCode', DriveSystemFolders.logInvestigate);
  }

  File _indexFile(Directory root) => File(p.join(root.path, 'index.json'));

  Future<LogInvestigateIndex> loadIndex() async {
    final root = await ensureRoot();
    final file = _indexFile(root);
    if (!await file.exists()) {
      return const LogInvestigateIndex();
    }
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, dynamic>) {
        return LogInvestigateIndex.fromJson(json);
      }
      if (json is Map) {
        return LogInvestigateIndex.fromJson(Map<String, dynamic>.from(json));
      }
    } catch (_) {}
    return const LogInvestigateIndex();
  }

  Future<void> saveIndex(LogInvestigateIndex index) async {
    final root = await ensureRoot();
    final file = _indexFile(root);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(index.toJson()),
    );
  }

  Future<String> packDirPath(String packId) async {
    final root = await ensureRoot();
    return p.join(root.path, 'packs', packId);
  }

  LogPackDatabase _dbFor(String packDir) {
    final path = LogPackDatabase.sqlitePathForPackDir(packDir);
    return _openDbs.putIfAbsent(path, () => LogPackDatabase(path));
  }

  void closeAll() {
    for (final db in _openDbs.values) {
      db.close();
    }
    _openDbs.clear();
  }

  /// ファイル内容から Pack を新規作成（または同 id を上書き）。
  Future<LogPackMeta> importExport({
    required String filePath,
    String? packId,
    String? name,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw ArgumentError('ファイルがありません: $filePath');
    }
    final text = await file.readAsString();
    final sourceName = p.basename(filePath);
    final chunks = _ingest.parse(text, sourceFile: sourceName);
    if (chunks.isEmpty) {
      throw StateError('ログイベントを抽出できませんでした');
    }

    final now = DateTime.now().toUtc();
    final id =
        (packId?.trim().isNotEmpty ?? false)
        ? packId!.trim()
        : 'pack_${now.millisecondsSinceEpoch}';
    final displayName =
        (name?.trim().isNotEmpty ?? false) ? name!.trim() : sourceName;

    DateTime? from;
    DateTime? to;
    for (final c in chunks) {
      final ts = c.timestamp;
      if (ts == null) continue;
      if (from == null || ts.isBefore(from)) from = ts;
      if (to == null || ts.isAfter(to)) to = ts;
    }

    final packDir = await packDirPath(id);
    await Directory(packDir).create(recursive: true);
    final sources = Directory(p.join(packDir, 'sources'));
    await sources.create(recursive: true);
    await file.copy(p.join(sources.path, sourceName));

    // 既存 DB ハンドルを閉じて作り直す。
    final sqlitePath = LogPackDatabase.sqlitePathForPackDir(packDir);
    _openDbs.remove(sqlitePath)?.close();
    final db = LogPackDatabase(sqlitePath);
    db.replaceAll(chunks);
    _openDbs[sqlitePath] = db;

    final meta = LogPackMeta(
      id: id,
      name: displayName,
      createdAt: now,
      updatedAt: now,
      sourceKind: sourceName.toLowerCase().endsWith('.json')
          ? 'cloudwatch_export'
          : 'plain_text',
      sourceFiles: [sourceName],
      chunkCount: chunks.length,
      timeRangeFrom: from,
      timeRangeTo: to,
    );
    await File(p.join(packDir, 'meta.json')).writeAsString(
      const JsonEncoder.withIndent('  ').convert(meta.toJson()),
    );

    final index = await loadIndex();
    final packs = <LogPackSummary>[
      for (final s in index.packs)
        if (s.id != id) s,
      meta.toSummary(),
    ];
    packs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await saveIndex(
      LogInvestigateIndex(
        selectedPackId: id,
        packs: packs,
      ),
    );
    return meta;
  }

  Future<LogPackMeta?> loadMeta(String packId) async {
    final dir = await packDirPath(packId);
    final file = File(p.join(dir, 'meta.json'));
    if (!await file.exists()) return null;
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, dynamic>) return LogPackMeta.fromJson(json);
      if (json is Map) {
        return LogPackMeta.fromJson(Map<String, dynamic>.from(json));
      }
    } catch (_) {}
    return null;
  }

  Future<List<LogSearchHit>> search({
    required String packId,
    required String query,
    int limit = 8,
    DateTime? from,
    DateTime? to,
    String? logStream,
    String? level,
  }) async {
    final dir = await packDirPath(packId);
    if (!await Directory(dir).exists()) return const [];
    return _dbFor(dir).search(
      query: query,
      limit: limit,
      from: from,
      to: to,
      logStream: logStream,
      level: level,
    );
  }

  Future<String> openChunk({
    required String packId,
    required String chunkId,
    int context = 2,
  }) async {
    final dir = await packDirPath(packId);
    if (!await Directory(dir).exists()) {
      return 'Pack がありません: $packId';
    }
    return _dbFor(dir).openChunkWithContext(chunkId, context: context);
  }

  Future<List<LogSavedQuery>> loadQueries() async {
    final root = await ensureRoot();
    final dir = Directory(p.join(root.path, 'queries'));
    if (!await dir.exists()) return const [];
    final out = <LogSavedQuery>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final json = jsonDecode(await entity.readAsString());
        if (json is Map<String, dynamic>) {
          out.add(LogSavedQuery.fromJson(json));
        } else if (json is Map) {
          out.add(LogSavedQuery.fromJson(Map<String, dynamic>.from(json)));
        }
      } catch (_) {}
    }
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  Future<LogSavedQuery> saveQuery(LogSavedQuery query) async {
    final root = await ensureRoot();
    final dir = Directory(p.join(root.path, 'queries'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final id = query.id.trim().isEmpty
        ? 'q_${DateTime.now().millisecondsSinceEpoch}'
        : query.id.trim();
    final now = DateTime.now().toUtc();
    final saved = LogSavedQuery(
      id: id,
      name: query.name,
      query: query.query,
      relativeTimeRange: query.relativeTimeRange,
      logStream: query.logStream,
      level: query.level,
      createdAt: query.createdAt.millisecondsSinceEpoch == 0
          ? now
          : query.createdAt,
      updatedAt: now,
      notes: query.notes,
    );
    await File(p.join(dir.path, '$id.json')).writeAsString(
      const JsonEncoder.withIndent('  ').convert(saved.toJson()),
    );
    return saved;
  }

  Future<void> deleteQuery(String queryId) async {
    final root = await ensureRoot();
    final file = File(p.join(root.path, 'queries', '$queryId.json'));
    if (await file.exists()) await file.delete();
  }

  /// 定型の relative を絶対時間へ。
  static ({DateTime? from, DateTime? to}) resolveRelativeTime(
    String? relative, {
    DateTime? now,
  }) {
    final n = (now ?? DateTime.now()).toUtc();
    switch (relative) {
      case 'last_24h':
        return (from: n.subtract(const Duration(hours: 24)), to: n);
      case 'last_7d':
        return (from: n.subtract(const Duration(days: 7)), to: n);
      default:
        return (from: null, to: null);
    }
  }
}
