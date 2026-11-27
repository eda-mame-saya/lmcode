import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/network/web_http_client.dart';
import '../domain/coding_registry_api.dart';
import 'coding_dependency_version_resolver.dart';

/// ローカル依存を優先し、不足時のみレジストリメタで版を確定して API 存在を見る。
final class CodingRegistryApiChecker {
  CodingRegistryApiChecker({
    required this.workspaceRoot,
    http.Client? httpClient,
    this.maxFiles = 40,
    this.maxFileChars = 12000,
  }) : _http = httpClient ?? createWebHttpClient(),
       _resolver = CodingDependencyVersionResolver(workspaceRoot);

  final String workspaceRoot;
  final int maxFiles;
  final int maxFileChars;
  final http.Client _http;
  final CodingDependencyVersionResolver _resolver;

  static const _timeout = Duration(seconds: 20);

  Future<CodingRegistryApiResult> check({
    required String library,
    required String symbol,
    String? version,
    String ecosystem = 'auto',
  }) async {
    final name = library.trim();
    final sym = symbol.trim();
    if (name.isEmpty) {
      return const CodingRegistryApiResult(
        library: '',
        symbol: '',
        version: '',
        ecosystem: 'auto',
        verdict: CodingRegistryApiVerdict.unknown,
        source: 'input',
        detail: 'library が空です',
      );
    }
    if (sym.isEmpty) {
      return CodingRegistryApiResult(
        library: name,
        symbol: '',
        version: '',
        ecosystem: ecosystem,
        verdict: CodingRegistryApiVerdict.unknown,
        source: 'input',
        detail: 'symbol が空です',
      );
    }

    final resolved = await _resolver.resolve(name, ecosystem: ecosystem);
    final eco = (resolved?.ecosystem ?? _guessEco(ecosystem, name)).toLowerCase();
    var ver = (version?.trim().isNotEmpty ?? false)
        ? version!.trim()
        : (resolved?.version ?? '');

    // 1) ローカル依存の公開面
    final localRoot = resolved?.localRoot;
    if (localRoot != null && localRoot.isNotEmpty) {
      final index = await _buildLocalApiIndex(localRoot, eco);
      if (index.trim().isNotEmpty) {
        final verdict = codingMatchSymbolInApiIndex(
          indexText: index,
          symbol: sym,
        );
        return CodingRegistryApiResult(
          library: name,
          symbol: sym,
          version: ver,
          ecosystem: eco,
          verdict: verdict,
          source: 'local:${resolved?.sourceHint ?? 'cache'}',
          sourceUrl: '',
          detail: verdict == CodingRegistryApiVerdict.found
              ? 'ローカル依存（$ver）の公開面に `${sym}` が見つかりました。'
              : verdict == CodingRegistryApiVerdict.notFound
              ? 'ローカル依存（$ver）の公開面に `${sym}` は見つかりませんでした。'
                    '存在しない API の可能性があります。hover / check_package_api で確認し直してください。'
              : 'ローカル索引では判定できませんでした。',
        );
      }
    }

    // 2) ネット: 版の確定＋メタ（API 一覧は取れないので版事実のみ。存在は unknown）
    try {
      final remote = await _fetchRegistryMeta(name, ver, eco);
      if (remote != null) {
        ver = remote.version.isNotEmpty ? remote.version : ver;
        return CodingRegistryApiResult(
          library: name,
          symbol: sym,
          version: ver,
          ecosystem: eco,
          verdict: CodingRegistryApiVerdict.unknown,
          source: remote.source,
          sourceUrl: remote.url,
          detail:
              'パッケージはレジストリにあります（version=$ver）。'
              '公開 API 一覧はこの経路では取れないため、ローカル依存のインストールか'
              ' hover / go_to_definition で `${sym}` を確認してください。\n'
              '${remote.summary}'.trim(),
        );
      }
    } catch (e) {
      return CodingRegistryApiResult(
        library: name,
        symbol: sym,
        version: ver,
        ecosystem: eco,
        verdict: CodingRegistryApiVerdict.unknown,
        source: 'registry:error',
        detail: 'レジストリ取得失敗: $e。ローカル調査で続行してください。',
      );
    }

    return CodingRegistryApiResult(
      library: name,
      symbol: sym,
      version: ver,
      ecosystem: eco,
      verdict: CodingRegistryApiVerdict.unknown,
      source: 'none',
      detail:
          '依存がローカルに無く、レジストリからも版を確定できませんでした。'
          'pub get / npm install 後に再確認するか、hover を使ってください。',
    );
  }

  String _guessEco(String ecoArg, String name) {
    final a = ecoArg.toLowerCase();
    if (a != 'auto' && a.isNotEmpty) return a;
    if (name.startsWith('@')) return 'npm';
    return 'dart';
  }

  Future<String> _buildLocalApiIndex(String root, String eco) async {
    final files = <File>[];
    if (eco == 'npm' || eco == 'node' || eco == 'js') {
      for (final rel in const [
        'index.js',
        'index.mjs',
        'index.d.ts',
        'dist/index.d.ts',
        'lib/index.js',
      ]) {
        final f = File(p.join(root, rel));
        if (await f.exists()) files.add(f);
      }
      final types = Directory(p.join(root, 'types'));
      if (await types.exists()) {
        await for (final entity in types.list(recursive: true)) {
          if (entity is! File) continue;
          if (!entity.path.endsWith('.d.ts')) continue;
          files.add(entity);
          if (files.length >= maxFiles) break;
        }
      }
    } else if (eco == 'pypi' || eco == 'python' || eco == 'pip') {
      await for (final entity in Directory(root).list(recursive: true)) {
        if (entity is! File) continue;
        if (!entity.path.endsWith('.py')) continue;
        if (entity.path.contains('${p.separator}test')) continue;
        files.add(entity);
        if (files.length >= maxFiles) break;
      }
    } else {
      final lib = Directory(p.join(root, 'lib'));
      if (await lib.exists()) {
        await for (final entity in lib.list(recursive: true)) {
          if (entity is! File) continue;
          if (!entity.path.endsWith('.dart')) continue;
          files.add(entity);
          if (files.length >= maxFiles) break;
        }
      }
    }

    final buf = StringBuffer();
    var count = 0;
    for (final file in files) {
      if (count >= maxFiles) break;
      try {
        var text = await file.readAsString();
        if (text.trim().isEmpty) continue;
        if (text.length > maxFileChars) {
          text = text.substring(0, maxFileChars);
        }
        // private っぽい行を薄くする（完全除去はしない）。
        final kept = StringBuffer();
        for (final line in text.split('\n')) {
          final t = line.trimLeft();
          if (t.startsWith('_') || t.contains(' _')) continue;
          kept.writeln(line);
        }
        buf
          ..writeln('## ${p.relative(file.path, from: root)}')
          ..writeln(kept)
          ..writeln();
        count++;
      } catch (_) {}
    }
    return buf.toString();
  }

  Future<_RegistryMeta?> _fetchRegistryMeta(
    String name,
    String version,
    String eco,
  ) async {
    if (eco == 'npm' || eco == 'node' || eco == 'js') {
      return _fetchNpmMeta(name, version);
    }
    if (eco == 'pypi' || eco == 'python' || eco == 'pip') {
      return _fetchPypiMeta(name, version);
    }
    return _fetchPubMeta(name, version);
  }

  Future<_RegistryMeta?> _fetchPubMeta(String name, String version) async {
    var ver = version;
    final meta = await _getJson(
      Uri.parse('https://pub.dev/api/packages/${Uri.encodeComponent(name)}'),
    );
    if (meta == null) return null;
    if (ver.isEmpty) {
      final latest = meta['latest'];
      if (latest is Map) {
        ver = '${latest['version'] ?? ''}'.trim();
      }
    }
    final pubspec = meta['latest'] is Map
        ? (meta['latest'] as Map)['pubspec']
        : null;
    final desc = pubspec is Map
        ? '${pubspec['description'] ?? ''}'.trim()
        : '';
    return _RegistryMeta(
      version: ver,
      source: 'pub.dev:api',
      url: ver.isEmpty
          ? 'https://pub.dev/packages/$name'
          : 'https://pub.dev/packages/$name/versions/$ver',
      summary: desc,
    );
  }

  Future<_RegistryMeta?> _fetchNpmMeta(String name, String version) async {
    var ver = version;
    final meta = await _getJson(
      Uri.parse('https://registry.npmjs.org/${_npmEncode(name)}'),
    );
    if (meta == null) return null;
    if (ver.isEmpty) {
      final tags = meta['dist-tags'];
      if (tags is Map) {
        ver = '${tags['latest'] ?? ''}'.trim();
      }
    }
    final desc = '${meta['description'] ?? ''}'.trim();
    return _RegistryMeta(
      version: ver,
      source: 'npm:registry',
      url: ver.isEmpty
          ? 'https://www.npmjs.com/package/$name'
          : 'https://www.npmjs.com/package/$name/v/$ver',
      summary: desc,
    );
  }

  Future<_RegistryMeta?> _fetchPypiMeta(String name, String version) async {
    final path = version.isEmpty
        ? 'https://pypi.org/pypi/${Uri.encodeComponent(name)}/json'
        : 'https://pypi.org/pypi/${Uri.encodeComponent(name)}'
            '/${Uri.encodeComponent(version)}/json';
    final meta = await _getJson(Uri.parse(path));
    if (meta == null) return null;
    final info = meta['info'];
    if (info is! Map) return null;
    final ver = '${info['version'] ?? version}'.trim();
    final summary = '${info['summary'] ?? ''}'.trim();
    return _RegistryMeta(
      version: ver,
      source: 'pypi:json',
      url: 'https://pypi.org/project/$name/${ver.isEmpty ? '' : '$ver/'}',
      summary: summary,
    );
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    final res = await _http.get(uri).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return null;
  }

  String _npmEncode(String name) {
    if (name.startsWith('@')) {
      final slash = name.indexOf('/');
      if (slash > 0) {
        return '${Uri.encodeComponent(name.substring(0, slash))}'
            '/${Uri.encodeComponent(name.substring(slash + 1))}';
      }
    }
    return Uri.encodeComponent(name);
  }
}

final class _RegistryMeta {
  const _RegistryMeta({
    required this.version,
    required this.source,
    required this.url,
    required this.summary,
  });

  final String version;
  final String source;
  final String url;
  final String summary;
}
