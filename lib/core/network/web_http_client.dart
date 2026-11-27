import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'web_proxy_settings.dart';

/// 現在有効な Web 取得用プロキシ設定（S11 保存時／起動時に更新）。
///
/// [createWebHttpClient] で作った Client は接続のたびにここを参照するため、
/// 設定を保存した直後から（既存 Client にも）反映される。
abstract final class WebProxyRuntime {
  static WebProxySettings _current = const WebProxySettings();

  static WebProxySettings get current => _current;

  static void update(WebProxySettings settings) {
    _current = settings;
  }
}

/// 外向き Web 取得用 HTTP Client（S11 のプロキシ設定を適用）。
///
/// localhost 宛（llama-server／Strata）には使わないこと。
http.Client createWebHttpClient({WebProxySettings? override}) {
  final inner = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..findProxy = (uri) => (override ?? WebProxyRuntime.current).findProxy(uri);
  return IOClient(inner);
}

/// プロキシ疎通確認の結果。
typedef WebProxyTestResult = ({bool ok, String message});

/// [settings] で外向き HTTPS が通るか確認する（保存前の入力値でも可）。
Future<WebProxyTestResult> testWebProxy(
  WebProxySettings settings, {
  Uri? target,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final uri = target ?? Uri.parse('https://example.com/');
  final client = createWebHttpClient(override: settings);
  try {
    final response = await client
        .get(uri, headers: const {'User-Agent': 'LMCode-ProxyTest/1.0'})
        .timeout(timeout);
    if (response.statusCode == 407) {
      return (ok: false, message: 'プロキシ認証が必要です（HTTP 407）。ユーザー名／パスワードを確認してください');
    }
    return (
      ok: response.statusCode >= 200 && response.statusCode < 400,
      message: 'HTTP ${response.statusCode}（${uri.host}）',
    );
  } on SocketException catch (e) {
    return (ok: false, message: '接続できません: ${e.message}');
  } on HandshakeException catch (e) {
    return (ok: false, message: 'TLS 接続に失敗: ${e.message}');
  } on HttpException catch (e) {
    return (ok: false, message: 'HTTP エラー: ${e.message}');
  } on Exception catch (e) {
    return (ok: false, message: '失敗: $e');
  } finally {
    client.close();
  }
}
