import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/log_investigate/data/log_pack_database.dart';
import 'package:lmcode/features/log_investigate/domain/log_investigate_models.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  late LogPackDatabase db;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('log_pack_');
    db = LogPackDatabase(p.join(tmp.path, 'pack.sqlite'));
  });

  tearDown(() {
    db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('FTS search finds ERROR by keyword', () {
    db.replaceAll([
      LogChunk(
        id: 'c0',
        ordinal: 0,
        message: 'INFO hello',
        timestamp: DateTime.utc(2026, 12, 1, 0, 0),
        logStream: 'api',
        level: 'INFO',
      ),
      LogChunk(
        id: 'c1',
        ordinal: 1,
        message: 'ERROR timeout calling payment',
        timestamp: DateTime.utc(2026, 12, 1, 1, 0),
        logStream: 'api',
        level: 'ERROR',
      ),
    ]);

    final hits = db.search(query: 'timeout payment', limit: 5);
    expect(hits, isNotEmpty);
    expect(hits.first.id, 'c1');

    final body = db.openChunkWithContext('c1', context: 1);
    expect(body, contains('ERROR timeout'));
    expect(body, contains('INFO hello'));
  });

  test('level filter', () {
    db.replaceAll([
      const LogChunk(
        id: 'a',
        ordinal: 0,
        message: 'ERROR payment failed',
        level: 'ERROR',
      ),
      const LogChunk(
        id: 'b',
        ordinal: 1,
        message: 'WARN payment slow',
        level: 'WARN',
      ),
    ]);
    final hits = db.search(query: 'payment', level: 'ERROR');
    expect(hits.length, 1);
    expect(hits.first.id, 'a');
  });
}
