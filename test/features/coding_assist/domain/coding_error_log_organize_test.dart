import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_community_search.dart';
import 'package:lmcode/features/coding_assist/domain/coding_error_log_organize.dart';
import 'package:lmcode/features/coding_assist/domain/coding_local_rag.dart';

void main() {
  group('codingOrganizeErrorLog', () {
    test('analyze 形式を正規化一覧に載せる', () {
      const log = '''
Analyzing lib...
  error • Undefined name 'foo' • lib/a.dart:10:3 • undefined_identifier
  error • Unused import • lib/b.dart:1:8 • unused_import
''';
      final out = codingOrganizeErrorLog(log);
      expect(out, contains('【エラーログ整理・ローカルのみ】'));
      expect(out, contains('正規化一覧'));
      expect(out, contains('undefined_identifier'));
      expect(out, isNot(contains('lib/a.dart:10:3')));
      expect(out, contains('外向きについて'));
    });

    test('deep だと次アクションが厚い', () {
      final out = codingOrganizeErrorLog('Error: boom', deep: true);
      expect(out, contains('search_community'));
    });
  });

  group('codingSanitizeCommunityQuery', () {
    test('絶対パスと行番号を落とす', () {
      final q = codingSanitizeCommunityQuery(
        'Error at /Users/me/proj/lib/a.dart:12:3 Undefined name foo',
      );
      expect(q, isNot(contains('/Users/')));
      expect(q, isNot(contains(':12:3')));
      expect(q.toLowerCase(), contains('undefined'));
    });
  });

  group('codingLocalRetrieve', () {
    test('クエリに合うチャンクを返す', () {
      final out = codingLocalRetrieve(
        query: '認証',
        chunks: const [
          CodingLocalRagChunk(
            path: 'docs/auth.md',
            body: '認証フローは OAuth を使う。',
          ),
          CodingLocalRagChunk(
            path: 'README.md',
            body: 'セットアップ手順',
          ),
        ],
      );
      expect(out, contains('docs/auth.md'));
      expect(out, contains('OAuth'));
    });
  });

  group('upstream memos json', () {
    test('往復できる', () {
      final memos = [
        CodingUpstreamMemo(
          id: 'm1',
          title: '用語: テナント',
          body: '1顧客＝1テナント',
          updatedAtMs: 1,
        ),
      ];
      final raw = codingUpstreamMemosToJson(memos);
      final back = codingUpstreamMemosFromJson(raw);
      expect(back, hasLength(1));
      expect(back.first.title, '用語: テナント');
    });
  });
}
