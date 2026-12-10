import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../domain/log_investigate_models.dart';

/// Pack 1件分の SQLite（chunks + FTS5）。
final class LogPackDatabase {
  LogPackDatabase(this.dbPath);

  final String dbPath;
  Database? _db;

  Database get _database {
    final existing = _db;
    if (existing != null) return existing;
    final file = File(dbPath);
    file.parent.createSync(recursive: true);
    final opened = sqlite3.open(dbPath);
    opened.execute('PRAGMA journal_mode=WAL;');
    opened.execute('''
CREATE TABLE IF NOT EXISTS chunks (
  id TEXT PRIMARY KEY,
  ordinal INTEGER NOT NULL,
  timestamp TEXT,
  log_stream TEXT NOT NULL DEFAULT '',
  log_group TEXT NOT NULL DEFAULT '',
  level TEXT NOT NULL DEFAULT '',
  message TEXT NOT NULL,
  source_file TEXT NOT NULL DEFAULT '',
  raw_json TEXT NOT NULL DEFAULT ''
);
''');
    opened.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
  id UNINDEXED,
  message,
  log_stream,
  tokenize='unicode61'
);
''');
    _db = opened;
    return opened;
  }

  void close() {
    _db?.close();
    _db = null;
  }

  /// 既存データを捨てて [chunks] で作り直す。
  void replaceAll(List<LogChunk> chunks) {
    final db = _database;
    db.execute('DELETE FROM chunks_fts;');
    db.execute('DELETE FROM chunks;');
    final insert = db.prepare('''
INSERT INTO chunks (
  id, ordinal, timestamp, log_stream, log_group, level, message, source_file, raw_json
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
''');
    final insertFts = db.prepare('''
INSERT INTO chunks_fts (id, message, log_stream) VALUES (?, ?, ?);
''');
    db.execute('BEGIN;');
    try {
      for (final c in chunks) {
        insert.execute([
          c.id,
          c.ordinal,
          c.timestamp?.toUtc().toIso8601String(),
          c.logStream,
          c.logGroup,
          c.level,
          c.message,
          c.sourceFile,
          c.rawJson,
        ]);
        insertFts.execute([c.id, c.message, c.logStream]);
      }
      db.execute('COMMIT;');
    } catch (e) {
      db.execute('ROLLBACK;');
      rethrow;
    } finally {
      insert.close();
      insertFts.close();
    }
  }

  List<LogSearchHit> search({
    required String query,
    int limit = 8,
    DateTime? from,
    DateTime? to,
    String? logStream,
    String? level,
  }) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final match = _ftsMatchQuery(q);
    if (match.isEmpty) return const [];

    final where = <String>['chunks_fts MATCH ?'];
    final params = <Object?>[match];
    if (from != null) {
      where.add("c.timestamp >= ?");
      params.add(from.toUtc().toIso8601String());
    }
    if (to != null) {
      where.add("c.timestamp <= ?");
      params.add(to.toUtc().toIso8601String());
    }
    final stream = logStream?.trim() ?? '';
    if (stream.isNotEmpty) {
      where.add('c.log_stream = ?');
      params.add(stream);
    }
    final lv = level?.trim() ?? '';
    if (lv.isNotEmpty) {
      where.add('UPPER(c.level) = ?');
      params.add(lv.toUpperCase());
    }
    params.add(limit.clamp(1, 50));

    final sql =
        '''
SELECT c.id, c.ordinal, c.message, c.timestamp, c.log_stream, c.level,
       bm25(chunks_fts) AS score,
       snippet(chunks_fts, 1, '[', ']', '…', 12) AS snip
FROM chunks_fts
JOIN chunks c ON c.id = chunks_fts.id
WHERE ${where.join(' AND ')}
ORDER BY score
LIMIT ?
''';
    try {
      final rows = _database.select(sql, params);
      return [
        for (final row in rows)
          LogSearchHit(
            id: '${row['id']}',
            ordinal: (row['ordinal'] as int?) ?? 0,
            message: '${row['message']}',
            score: (row['score'] as num?)?.toDouble() ?? 0,
            timestamp: DateTime.tryParse('${row['timestamp'] ?? ''}')?.toUtc(),
            logStream: '${row['log_stream'] ?? ''}',
            level: '${row['level'] ?? ''}',
            snippet: '${row['snip'] ?? ''}',
          ),
      ];
    } on SqliteException {
      // 不正な MATCH 構文はフレーズ検索に落とす。
      final fallback = '"${q.replaceAll('"', '""')}"';
      final retryParams = <Object?>[
        fallback,
        ...params.skip(1),
      ];
      try {
        final rows = _database.select(sql, retryParams);
        return [
          for (final row in rows)
            LogSearchHit(
              id: '${row['id']}',
              ordinal: (row['ordinal'] as int?) ?? 0,
              message: '${row['message']}',
              score: (row['score'] as num?)?.toDouble() ?? 0,
              timestamp: DateTime.tryParse(
                '${row['timestamp'] ?? ''}',
              )?.toUtc(),
              logStream: '${row['log_stream'] ?? ''}',
              level: '${row['level'] ?? ''}',
              snippet: '${row['snip'] ?? ''}',
            ),
        ];
      } on SqliteException {
        return const [];
      }
    }
  }

  LogChunk? openChunk(String id, {int context = 2}) {
    final cid = id.trim();
    if (cid.isEmpty) return null;
    final rows = _database.select(
      'SELECT * FROM chunks WHERE id = ? LIMIT 1',
      [cid],
    );
    if (rows.isEmpty) return null;
    return _rowToChunk(rows.first);
  }

  /// [id] の前後 [context] 件を結合した本文を返す。
  String openChunkWithContext(String id, {int context = 2}) {
    final center = openChunk(id);
    if (center == null) return 'チャンクが見つかりません: $id';
    final ctx = context.clamp(0, 20);
    final rows = _database.select(
      '''
SELECT * FROM chunks
WHERE ordinal BETWEEN ? AND ?
ORDER BY ordinal
''',
      [center.ordinal - ctx, center.ordinal + ctx],
    );
    final buf = StringBuffer()
      ..writeln('【チャンク $id 前後】')
      ..writeln('center_ordinal: ${center.ordinal}');
    for (final row in rows) {
      final c = _rowToChunk(row);
      final mark = c.id == center.id ? '>>>' : '   ';
      final ts = c.timestamp?.toUtc().toIso8601String() ?? '';
      buf
        ..writeln('$mark [${c.id}] $ts stream=${c.logStream} level=${c.level}')
        ..writeln(c.message)
        ..writeln('---');
    }
    return buf.toString();
  }

  LogChunk _rowToChunk(Row row) {
    return LogChunk(
      id: '${row['id']}',
      ordinal: (row['ordinal'] as int?) ?? 0,
      message: '${row['message']}',
      timestamp: DateTime.tryParse('${row['timestamp'] ?? ''}')?.toUtc(),
      logStream: '${row['log_stream'] ?? ''}',
      logGroup: '${row['log_group'] ?? ''}',
      level: '${row['level'] ?? ''}',
      sourceFile: '${row['source_file'] ?? ''}',
      rawJson: '${row['raw_json'] ?? ''}',
    );
  }

  /// 自然文を FTS OR クエリへ。記号は落とす。
  static String _ftsMatchQuery(String query) {
    final tokens = query
        .split(RegExp(r'[\s　,，、。；;]+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .where((t) {
          final u = t.toUpperCase();
          return u != 'OR' && u != 'AND' && u != 'NOT';
        })
        .map((t) => t.replaceAll(RegExp(r'[^\w\-@./:*]'), ''))
        .where((t) => t.length >= 2)
        .toList();
    if (tokens.isEmpty) {
      final phrase = query.replaceAll('"', '""').trim();
      if (phrase.isEmpty) return '';
      return '"$phrase"';
    }
    // OR で広めに取り、bm25 で並べる。
    return tokens.map((t) {
      if (t.contains(' ') || t.contains('"')) {
        return '"${t.replaceAll('"', '""')}"';
      }
      return t;
    }).join(' OR ');
  }

  static String sqlitePathForPackDir(String packDir) =>
      p.join(packDir, 'pack.sqlite');
}
