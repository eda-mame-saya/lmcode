import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/generative_ai/domain/mmproj_companion.dart';

void main() {
  const body = 'gemma-4-12b-it-Q4_0.gguf';
  const siblings = [
    body,
    'mtp-gemma-4-12b-it-Q8_0.gguf',
    'mmproj-BF16.gguf',
    'mmproj-F16.gguf',
    'mmproj-gemma-4-12b-it-Q8_0.gguf',
    'mmproj-gemma-4-12b-it-BF16.gguf',
  ];

  test('mmproj と MTP と本体を区別する', () {
    expect(MmprojCompanion.isMmprojFileName('mmproj-BF16.gguf'), isTrue);
    expect(MmprojCompanion.isMmprojFileName('mmproj-gemma-4-12B-it-BF16.gguf'), isTrue);
    expect(MmprojCompanion.isMmprojFileName(body), isFalse);
    expect(MmprojCompanion.isMmprojFileName('mtp-gemma-4-12b-it-Q8_0.gguf'), isFalse);
  });

  test('系統が一致する mmproj だけを残し BF16 を先にする', () {
    expect(
      MmprojCompanion.candidates(
        targetFileName: body,
        siblingFileNames: siblings,
      ),
      [
        'mmproj-gemma-4-12b-it-BF16.gguf',
        'mmproj-gemma-4-12b-it-Q8_0.gguf',
      ],
    );
  });

  test('系統名の無い mmproj が1つならそれを使う', () {
    expect(
      MmprojCompanion.selectFileName(
        targetFileName: body,
        siblingFileNames: [body, 'mmproj-BF16.gguf', 'mtp-gemma-4-12b-it-Q8_0.gguf'],
        rememberedFileName: null,
      ),
      'mmproj-BF16.gguf',
    );
  });

  test('複数あって未選択なら選ばない。覚えたファイルは優先する', () {
    expect(
      MmprojCompanion.selectFileName(
        targetFileName: body,
        siblingFileNames: siblings,
        rememberedFileName: null,
      ),
      isNull,
    );
    expect(
      MmprojCompanion.selectFileName(
        targetFileName: body,
        siblingFileNames: siblings,
        rememberedFileName: 'mmproj-gemma-4-12b-it-Q8_0.gguf',
      ),
      'mmproj-gemma-4-12b-it-Q8_0.gguf',
    );
  });

  test('ファイルが無いときと複数のときで理由が違う', () {
    expect(
      MmprojCompanion.unavailableReason(
        enabled: true,
        selectedFileName: null,
        candidates: const [],
      ),
      contains('ありません'),
    );
    expect(
      MmprojCompanion.unavailableReason(
        enabled: true,
        selectedFileName: null,
        candidates: const ['a.gguf', 'b.gguf'],
      ),
      contains('複数'),
    );
    expect(
      MmprojCompanion.unavailableReason(
        enabled: false,
        selectedFileName: null,
        candidates: const [],
      ),
      isNull,
    );
  });
}
