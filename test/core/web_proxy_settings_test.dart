import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/core/network/web_proxy_settings.dart';

void main() {
  final target = Uri.parse('https://pub.dev/packages/http');

  group('WebProxySettings.findProxy', () {
    test('direct は常に DIRECT', () {
      const s = WebProxySettings(mode: WebProxyMode.direct);
      expect(s.findProxy(target), 'DIRECT');
    });

    test('manual は PROXY host:port', () {
      const s = WebProxySettings(
        mode: WebProxyMode.manual,
        host: 'proxy.example.com',
        port: 3128,
      );
      expect(s.findProxy(target), 'PROXY proxy.example.com:3128');
    });

    test('manual 認証付き', () {
      const s = WebProxySettings(
        mode: WebProxyMode.manual,
        host: 'proxy.example.com',
        port: 8080,
        username: 'user',
        password: 'p:ss',
      );
      expect(s.findProxy(target), 'PROXY user:p:ss@proxy.example.com:8080');
    });

    test('manual でホスト空は DIRECT', () {
      const s = WebProxySettings(mode: WebProxyMode.manual);
      expect(s.findProxy(target), 'DIRECT');
    });

    test('localhost は常に DIRECT', () {
      const s = WebProxySettings(
        mode: WebProxyMode.manual,
        host: 'proxy.example.com',
      );
      expect(s.findProxy(Uri.parse('http://127.0.0.1:8080/health')), 'DIRECT');
      expect(s.findProxy(Uri.parse('http://localhost:8090/')), 'DIRECT');
    });

    test('bypass: 完全一致・ドメイン接尾辞', () {
      const s = WebProxySettings(
        mode: WebProxyMode.manual,
        host: 'proxy.example.com',
        bypass: 'intranet.example.com, .corp.local\n*.internal.test',
      );
      expect(s.findProxy(Uri.parse('https://intranet.example.com/')), 'DIRECT');
      expect(s.findProxy(Uri.parse('https://wiki.corp.local/')), 'DIRECT');
      expect(s.findProxy(Uri.parse('https://corp.local/')), 'DIRECT');
      expect(s.findProxy(Uri.parse('https://a.internal.test/')), 'DIRECT');
      expect(
        s.findProxy(Uri.parse('https://notcorp.local/')),
        startsWith('PROXY'),
      );
      expect(s.findProxy(target), startsWith('PROXY'));
    });
  });

  group('入力正規化', () {
    test('normalizeHost', () {
      expect(WebProxySettings.normalizeHost('http://proxy.example.com:8080/'),
          'proxy.example.com');
      expect(WebProxySettings.normalizeHost(' proxy.example.com '),
          'proxy.example.com');
      expect(WebProxySettings.normalizeHost('http://u:p@proxy.example.com:80'),
          'proxy.example.com');
    });

    test('portFromHostInput', () {
      expect(WebProxySettings.portFromHostInput('http://p.example.com:3128'),
          3128);
      expect(WebProxySettings.portFromHostInput('p.example.com'), isNull);
    });

    test('credentialsAreSafe', () {
      expect(WebProxySettings.credentialsAreSafe('user', 'p:ss'), isTrue);
      expect(WebProxySettings.credentialsAreSafe('user', 'p@ss'), isFalse);
      expect(WebProxySettings.credentialsAreSafe('us:er', 'pass'), isFalse);
    });
  });
}
