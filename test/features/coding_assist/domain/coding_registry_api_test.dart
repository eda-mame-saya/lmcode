import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_registry_api.dart';

void main() {
  group('codingExtractRegistryApiSuspects', () {
    test('package import と Type.method を拾う', () {
      const patch = '''
*** Begin Patch
*** Add File: lib/x.dart
+import 'package:http/http.dart';
+
+Future<void> run(Client c) async {
+  await Client.fakeGet(Uri.parse('https://example.com'));
+}
*** End Patch
''';
      final suspects = codingExtractRegistryApiSuspects(patch);
      expect(suspects, isNotEmpty);
      expect(suspects.first.library, 'http');
      expect(suspects.first.symbol, 'Client.fakeGet');
    });

    test('flutter／自前っぽいだけで package が無ければ空', () {
      const patch = '''
+import 'package:flutter/material.dart';
+ThemeData.light();
''';
      expect(codingExtractRegistryApiSuspects(patch), isEmpty);
    });
  });

  group('codingMatchSymbolInApiIndex', () {
    const index = '''
class Client {
  Future<Response> get(Uri url) async {}
  Future<Response> post(Uri url) async {}
}
''';

    test('存在するメソッドは found', () {
      expect(
        codingMatchSymbolInApiIndex(indexText: index, symbol: 'Client.get'),
        CodingRegistryApiVerdict.found,
      );
    });

    test('無いメソッドは notFound', () {
      expect(
        codingMatchSymbolInApiIndex(
          indexText: index,
          symbol: 'Client.fakeGet',
        ),
        CodingRegistryApiVerdict.notFound,
      );
    });
  });

  group('codingRegistryApiGuardRepairMessage', () {
    test('miss 一覧を含める', () {
      final text = codingRegistryApiGuardRepairMessage(
        misses: const [
          CodingRegistryApiResult(
            library: 'http',
            symbol: 'Client.fakeGet',
            version: '1.2.0',
            ecosystem: 'dart',
            verdict: CodingRegistryApiVerdict.notFound,
            source: 'local:package_config',
            detail: 'ローカル依存に無い',
          ),
        ],
      );
      expect(text, contains('【アプリ・レジストリ／API ガード】'));
      expect(text, contains('Client.fakeGet'));
      expect(text, contains('http@1.2.0'));
    });
  });
}
