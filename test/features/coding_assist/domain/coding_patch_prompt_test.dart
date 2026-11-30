import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch_prompt.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  group('CodingPatchPrompt.rules', () {
    test('Update と Add の両方を含む', () {
      final text = CodingPatchPrompt.rules();
      expect(text, contains('`*** Update File: 相対パス`'));
      expect(text, contains('`*** Add File: 相対パス`'));
      expect(text, contains('既存ファイルの修正（Update File）:'));
      expect(text, contains('新規の挿入'));
      expect(text, contains('新規ファイル（Add File）:'));
    });

    test('update: false では既存修正の節を出さない', () {
      final text = CodingPatchPrompt.rules(update: false);
      expect(text, isNot(contains('`*** Update File: 相対パス`')));
      expect(text, isNot(contains('既存ファイルの修正（Update File）:')));
      expect(text, isNot(contains('新規の挿入')));
      expect(text, contains('新規ファイル（Add File）:'));
    });

    test('add: false では新規ファイルの節を出さない', () {
      final text = CodingPatchPrompt.rules(add: false);
      expect(text, isNot(contains('`*** Add File: 相対パス`')));
      expect(text, isNot(contains('新規ファイル（Add File）:')));
      expect(text, contains('既存ファイルの修正（Update File）:'));
    });

    test('bodyName が照合元の呼び名に入る', () {
      expect(
        CodingPatchPrompt.rules(bodyName: CodingPatchPrompt.bodyFromSupplied),
        contains('渡された本文 と一字一句同じ'),
      );
      expect(
        CodingPatchPrompt.rules(),
        contains('read_file の本文 と一字一句同じ'),
      );
    });

    test('曖昧だった表現を含まない', () {
      final text = CodingPatchPrompt.rules();
      expect(text, isNot(contains('極力')));
      expect(text, isNot(contains('1 Patch = ')));
    });
  });

  group('各プロンプトが共通ブロックを参照する', () {
    const kind = CodingWorkspaceKind.flutter;

    test('system はすべてのプロファイルで同じ規則を持つ', () {
      final rules = CodingPatchPrompt.rules();
      for (final k in CodingWorkspaceKind.values) {
        final text = CodingWorkspaceKindDetect.systemPrompt(
          k,
          applyCustom: false,
        );
        expect(text, contains(rules), reason: k.name);
      }
    });

    test('エラー解析', () {
      expect(
        codingAssistErrorAnalyzePrompt('x', kind: kind, applyCustom: false),
        contains(CodingPatchPrompt.rules()),
      );
      expect(
        codingAssistErrorAnalyzePrompt(
          'x',
          omitReadFile: true,
          kind: kind,
          applyCustom: false,
        ),
        contains(
          CodingPatchPrompt.rules(bodyName: CodingPatchPrompt.bodyFromSupplied),
        ),
      );
    });

    test('新規ソース提案とエラーの再現は Add のみ', () {
      final add = CodingPatchPrompt.rules(update: false);
      expect(
        codingAssistExpectFileOutputPrompt('', kind: kind, applyCustom: false),
        contains(add),
      );
      expect(
        codingAssistReproduceErrorPrompt('', kind: kind, applyCustom: false),
        contains(add),
      );
      expect(
        codingAssistExpectDocumentCreatePrompt('', applyCustom: false),
        contains(add),
      );
    });

    test('修正ソース提案とドキュメント修正は Update のみ', () {
      final update = CodingPatchPrompt.rules(add: false);
      expect(
        codingAssistExpectFixProposalPrompt('', kind: kind, applyCustom: false),
        contains(update),
      );
      expect(
        codingAssistExpectDocumentEditPrompt('', applyCustom: false),
        contains(update),
      );
    });

    test('見出しの印は変えない', () {
      expect(
        codingAssistErrorAnalyzePrompt('x', kind: kind, applyCustom: false),
        contains('【エラー解析の指示'),
      );
      expect(
        codingAssistExpectDocumentCreatePrompt('', applyCustom: false),
        contains('【ドキュメント作成の指示'),
      );
      expect(
        codingAssistExpectDocumentEditPrompt('', applyCustom: false),
        contains('【ドキュメント修正の指示'),
      );
    });
  });
}
