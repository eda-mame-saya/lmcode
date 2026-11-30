import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_library_docs.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  group('外部パッケージ: docs を先、hover で確認', () {
    test('ツール説明は docs を先に取り、hover で確認する', () {
      const text = codingLibraryDocsToolPromptBuiltIn;
      expect(text, contains('hover や依存の実体を見る前に fetch_library_docs'));
      expect(text, contains('docs と食い違うときは hover を取り'));
      expect(text, isNot(contains('ローカルで足りるときは呼ばない')));
      expect(text, isNot(contains('ローカル優先')));
    });

    test('自動実行の suffix も同じ順序で、使えないときの扱いがある', () {
      for (final text in [
        codingAutoExecuteNoReadFileSuffix,
        codingAutoExecuteAllowReadFileSuffix,
      ]) {
        expect(text, contains('先に fetch_library_docs'));
        expect(text, contains('fetch_library_docs が使えないとき'));
        expect(text, isNot(contains('ローカルで足りないときだけ')));
      }
    });

    test('シンボルツールの説明は docs が使えるときだけ docs を先にする', () {
      for (final kind in CodingWorkspaceKind.values) {
        final text = CodingWorkspaceKindDetect.symbolToolsFor(
          kind,
          applyCustom: false,
        );
        if (!text.contains('hover')) continue;
        expect(text, contains('fetch_library_docs が使えるときは、先に'), reason: kind.name);
        expect(text, contains('使えないときは hover'), reason: kind.name);
      }
    });

    test('＋の指示は docs → hover の順で、取れないときの行き先がある', () {
      final text = codingAssistFetchLatestDocsPrompt('x', applyCustom: false);
      expect(
        text.indexOf('先に取る'),
        lessThan(text.indexOf('hover / go_to_definition で確認する')),
      );
      expect(text, contains('使用中の版'));
      expect(text, contains('hover / go_to_definition で確認する'));
      expect(text, contains('ツールが使えない旨が返ったとき'));
    });
  });

  group('タスク分解: 件数の下限を置かない', () {
    test('「5個未満」が無く、水増しを確認項目にしている', () {
      final text = codingAssistTaskDecomposePrompt('x', applyCustom: false);
      expect(text, isNot(contains('5個未満')));
      expect(text, contains('1つで済む依頼は1タスクでよい'));
      expect(text, contains('数を増やすために足している'));
      expect(text, contains('件数の目安ではない'));
    });
  });
}
