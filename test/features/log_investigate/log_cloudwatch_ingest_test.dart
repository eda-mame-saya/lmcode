import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/log_investigate/domain/log_cloudwatch_ingest.dart';

void main() {
  const ingest = LogCloudWatchIngest();

  test('JSON Lines CloudWatch-like events', () {
    const text = '''
{"timestamp":1700000000000,"message":"ERROR timeout on /api","logStreamName":"api/prod"}
{"timestamp":1700000001000,"message":"INFO ok","logStreamName":"api/prod"}
''';
    final chunks = ingest.parse(text, sourceFile: 'export.json');
    expect(chunks.length, 2);
    expect(chunks.first.message, contains('ERROR timeout'));
    expect(chunks.first.logStream, 'api/prod');
    expect(chunks.first.level, 'ERROR');
    expect(chunks.first.timestamp, isNotNull);
  });

  test('JSON array', () {
    const text = '''
[
  {"@timestamp":"2026-12-01T00:00:00Z","@message":"WARN slow query","logStream":"db"},
  {"@timestamp":"2026-12-01T00:01:00Z","@message":"INFO done","logStream":"db"}
]
''';
    final chunks = ingest.parse(text, sourceFile: 'arr.json');
    expect(chunks.length, 2);
    expect(chunks.first.level, 'WARN');
    expect(chunks.first.logStream, 'db');
  });

  test('plain text lines', () {
    const text = '''
2026-12-01T10:00:00Z ERROR boom
2026-12-01T10:00:01Z INFO ok
''';
    final chunks = ingest.parse(text, sourceFile: 'a.log');
    expect(chunks.length, 2);
    expect(chunks.first.level, 'ERROR');
  });
}
