import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_url_fetch.dart';

void main() {
  group('codingParseFetchableUrl', () {
    test('https を許可する', () {
      expect(
        codingParseFetchableUrl('https://pub.dev/packages/http')?.host,
        'pub.dev',
      );
    });

    test('file:// を拒否する', () {
      expect(codingParseFetchableUrl('file:///tmp/a.html'), isNull);
    });

    test('相対パスを拒否する', () {
      expect(codingParseFetchableUrl('/etc/passwd'), isNull);
    });
  });

  group('codingExtractHttpUrls', () {
    test('本文から URL を出現順に抽出する', () {
      const text =
          '見て https://example.com/a と https://example.com/b と https://example.com/a';
      expect(codingExtractHttpUrls(text), [
        'https://example.com/a',
        'https://example.com/b',
      ]);
    });

    test('末尾の句読点を落とす', () {
      expect(
        codingExtractHttpUrls('docs: https://dart.dev/guides.'),
        ['https://dart.dev/guides'],
      );
    });
  });

  group('codingExtractReadableText', () {
    test('HTML から script を除き本文を残す', () {
      const html = '''
<html><head><title>Hello</title>
<script>evil()</script>
<style>.x{color:red}</style>
</head><body><p>本文です</p></body></html>
''';
      final text = codingExtractReadableText(html, contentType: 'text/html');
      expect(text, contains('Hello'));
      expect(text, contains('本文です'));
      expect(text, isNot(contains('evil')));
      expect(text, isNot(contains('color:red')));
    });
  });

  group('codingUrlFetchClip', () {
    test('上限を超えたら省略する', () {
      final body = 'a' * 100;
      final clipped = codingUrlFetchClip(body, maxChars: 10);
      expect(clipped.startsWith('aaaaaaaaaa'), isTrue);
      expect(clipped, contains('…'));
    });
  });
}
