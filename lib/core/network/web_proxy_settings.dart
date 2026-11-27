import 'dart:io';

import 'package:equatable/equatable.dart';

/// 外向き Web 取得（`fetch_url`／docs／community／registry）のプロキシ方式。
enum WebProxyMode {
  /// 環境変数（`HTTPS_PROXY`／`HTTP_PROXY`／`NO_PROXY` 等）に従う。未設定なら直接接続。
  environment('environment', '環境変数に従う（既定）'),

  /// プロキシを使わず直接接続する。
  direct('direct', 'プロキシを使わない'),

  /// ホスト／ポートを手動指定する。
  manual('manual', '手動で指定');

  const WebProxyMode(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static WebProxyMode fromStorage(String? raw) {
    for (final mode in values) {
      if (mode.storageValue == raw) return mode;
    }
    return WebProxyMode.environment;
  }
}

/// Web 取得用プロキシ設定（S11 §4.7）。
///
/// ローカル LLM（`127.0.0.1`／llama-server／Strata）への通信には適用しない。
class WebProxySettings extends Equatable {
  const WebProxySettings({
    this.mode = WebProxyMode.environment,
    this.host = '',
    this.port = defaultPort,
    this.username = '',
    this.password = '',
    this.bypass = '',
  });

  static const defaultPort = 8080;

  final WebProxyMode mode;

  /// プロキシのホスト名（スキームなし）。例: `proxy.example.com`
  final String host;
  final int port;

  /// 認証が不要なら空。
  final String username;
  final String password;

  /// プロキシを経由しない宛先（カンマ／空白／改行区切り）。
  /// ホスト名・ドメイン接尾辞・IP のみ（CIDR は非対応）。例: `intranet.example.com, .corp.local, 10.0.0.5`
  /// `localhost`／`127.0.0.1`／`::1` は常に直接接続。
  final String bypass;

  bool get isManual => mode == WebProxyMode.manual;

  bool get hasManualEndpoint => host.trim().isNotEmpty;

  bool get hasCredentials => username.trim().isNotEmpty;

  /// 手動指定のときだけ有効。
  bool get usesManualProxy => isManual && hasManualEndpoint;

  List<String> get bypassEntries => [
        for (final raw in bypass.split(RegExp(r'[,;\s]+')))
          if (raw.trim().isNotEmpty) raw.trim().toLowerCase(),
      ];

  /// 入力文字列からホスト名だけを取り出す（`http://` や末尾 `/`・`:port` は除去）。
  static String normalizeHost(String raw) {
    var value = raw.trim();
    value = value.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*://'), '');
    final at = value.lastIndexOf('@');
    if (at >= 0) value = value.substring(at + 1);
    value = value.split('/').first;
    // IPv6 リテラル `[::1]:8080` は角括弧内を保持
    if (value.startsWith('[')) {
      final close = value.indexOf(']');
      if (close > 0) return value.substring(0, close + 1);
    }
    final colon = value.indexOf(':');
    if (colon >= 0) value = value.substring(0, colon);
    return value.trim();
  }

  /// `host:port` 形式を分解する（ホスト欄に貼り付けられた場合の補助）。
  static int? portFromHostInput(String raw) {
    var value = raw.trim().replaceFirst(
          RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*://'),
          '',
        );
    final at = value.lastIndexOf('@');
    if (at >= 0) value = value.substring(at + 1);
    value = value.split('/').first;
    final match = RegExp(r':(\d{1,5})$').firstMatch(value);
    if (match == null) return null;
    final port = int.tryParse(match.group(1)!);
    if (port == null || port < 1 || port > 65535) return null;
    return port;
  }

  /// 認証情報に使えない文字（Dart `findProxy` の `user:pass@host` 組み立てを壊すもの）。
  static bool credentialsAreSafe(String username, String password) {
    bool bad(String v) => v.contains('@') || v.contains(RegExp(r'\s'));
    return !bad(username) && !bad(password) && !username.contains(':');
  }

  /// [url] に対する `HttpClient.findProxy` の戻り値。
  String findProxy(Uri url) {
    if (_isLoopback(url.host)) return 'DIRECT';
    switch (mode) {
      case WebProxyMode.direct:
        return 'DIRECT';
      case WebProxyMode.environment:
        return HttpClient.findProxyFromEnvironment(url);
      case WebProxyMode.manual:
        if (!hasManualEndpoint) return 'DIRECT';
        if (_matchesBypass(url.host)) return 'DIRECT';
        final auth = hasCredentials
            ? '${username.trim()}:$password@'
            : '';
        return 'PROXY $auth${normalizeHost(host)}:$port';
    }
  }

  bool _matchesBypass(String urlHost) {
    final target = urlHost.toLowerCase();
    for (final entry in bypassEntries) {
      if (entry == '*') return true;
      var pattern = entry;
      if (pattern.startsWith('*.')) pattern = pattern.substring(1);
      if (pattern.startsWith('.')) {
        // `.corp.local` → corp.local 自身とそのサブドメイン
        if (target == pattern.substring(1) || target.endsWith(pattern)) {
          return true;
        }
      } else if (target == pattern) {
        return true;
      }
    }
    return false;
  }

  static bool _isLoopback(String host) {
    final h = host.toLowerCase();
    return h == 'localhost' || h == '127.0.0.1' || h == '::1' || h == '[::1]';
  }

  WebProxySettings copyWith({
    WebProxyMode? mode,
    String? host,
    int? port,
    String? username,
    String? password,
    String? bypass,
  }) {
    return WebProxySettings(
      mode: mode ?? this.mode,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      password: password ?? this.password,
      bypass: bypass ?? this.bypass,
    );
  }

  @override
  List<Object?> get props => [mode, host, port, username, password, bypass];
}
