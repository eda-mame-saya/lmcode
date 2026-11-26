import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_fail_driven_web.dart';
import 'package:lmcode/features/coding_assist/domain/coding_pattern.dart';
import 'package:lmcode/features/coding_assist/domain/coding_retrieve_policy.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  group('codingFailDrivenSearchQueries', () {
    test('analyze エラーから正規化クエリを作る', () {
      const log = '''
  error • Undefined name 'foo' • lib/a.dart:10:3 • undefined_identifier
  error • The method 'bar' isn't defined • lib/b.dart:2:1 • undefined_method
''';
      final queries = codingFailDrivenSearchQueries(log);
      expect(queries, isNotEmpty);
      expect(queries.length, lessThanOrEqualTo(codingFailDrivenMaxQueries));
      for (final q in queries) {
        expect(q, isNot(contains('lib/a.dart:10')));
        expect(q.toLowerCase(), anyOf(contains('undefined'), contains('foo'), contains('bar')));
      }
    });
  });

  group('codingFailDrivenEvidenceBlock', () {
    test('空なら空文字', () {
      expect(codingFailDrivenEvidenceBlock(hits: const []), isEmpty);
    });

    test('ヒットをプロンプト用に整形', () {
      final block = codingFailDrivenEvidenceBlock(
        hits: const [
          (
            query: 'Undefined name foo',
            result: 'query: x\nhits: 1\n---\n1. title\n   url: https://stackoverflow.com/q/1',
          ),
        ],
      );
      expect(block, contains('【失敗駆動の事例検索・参考】'));
      expect(block, contains('Undefined name foo'));
      expect(block, contains('stackoverflow.com'));
    });
  });

  group('A2 capabilities', () {
    test('docs パターンは失敗ターンで community が開く', () {
      final normal = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docs,
        ragDepth: CodingRagDepth.workspace,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(normal.community, isFalse);
      expect(normal.failDrivenWeb, isTrue);
      expect(normal.failDrivenActive, isFalse);

      final fail = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docs,
        ragDepth: CodingRagDepth.workspace,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
        failContext: true,
      );
      expect(fail.community, isTrue);
      expect(fail.failDrivenActive, isTrue);
      expect(fail.allowsNormalizedErrorSearch, isTrue);
    });

    test('off／onDemand は失敗駆動しない', () {
      for (final mode in [CodingWebMode.off, CodingWebMode.onDemand]) {
        final caps = CodingRetrieveCapabilities.resolve(
          webMode: mode,
          ragDepth: CodingRagDepth.keyword,
          userDocsEnabled: true,
          userCommunityEnabled: true,
        userUrlFetchEnabled: true,
          allowOutboundErrorLogs: true,
          failContext: true,
        );
        expect(caps.failDrivenWeb, isFalse, reason: '$mode');
        expect(caps.failDrivenActive, isFalse, reason: '$mode');
        expect(caps.community, isFalse, reason: '$mode');
      }
    });
  });

  group('codingAssistAutoVerifyFixPrompt + webEvidence', () {
    test('事例ブロックがエラー解析の前に入る', () {
      final prompt = codingAssistAutoVerifyFixPrompt(
        setNumber: 1,
        maxSets: 3,
        commandLabel: 'flutter analyze',
        log: 'error • boom • lib/a.dart:1:1 • x',
        webEvidence: '【失敗駆動の事例検索・参考】\nexample',
      );
      expect(prompt, contains('【自動検証 1/3】flutter analyze'));
      expect(prompt, contains('【失敗駆動の事例検索・参考】'));
      expect(prompt, contains('【エラー解析の指示'));
      expect(
        prompt.indexOf('【失敗駆動の事例検索'),
        lessThan(prompt.indexOf('【エラー解析の指示')),
      );
    });
  });
}
