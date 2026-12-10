import 'dart:io';

import 'package:path/path.dart' as p;

/// S11 `pio_path`、無ければ PlatformIO の標準インストール場所。
///
/// どちらも無ければ null。呼び出し側は `pio` のままログインシェルの PATH に任せる。
abstract final class CodingPioResolver {
  static Future<String?> resolve(
    String? configuredPath, {
    String? homeDirectory,
  }) async {
    final home = (homeDirectory ??
            Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            '')
        .trim();
    final configured = _prepare(configuredPath, home);
    if (configured.isNotEmpty) {
      final found = await _fromConfigured(configured);
      return found ?? configured;
    }
    if (home.isEmpty) return null;
    for (final candidate in _standardCandidates(home)) {
      if (await File(candidate).exists()) return p.normalize(candidate);
    }
    return null;
  }

  /// 公式インストーラと VS Code 拡張が置く場所。シェルの PATH には入らないことが多い。
  static List<String> _standardCandidates(String home) => [
        p.join(home, '.platformio', 'penv', 'bin', 'pio'),
        p.join(home, '.platformio', 'penv', 'bin', 'pio.exe'),
        p.join(home, '.platformio', 'penv', 'Scripts', 'pio.exe'),
      ];

  static const _insideDirectory = <List<String>>[
    ['pio'],
    ['pio.exe'],
    ['pio.cmd'],
    ['bin', 'pio'],
    ['bin', 'pio.exe'],
    ['Scripts', 'pio.exe'],
    ['penv', 'bin', 'pio'],
    ['penv', 'bin', 'pio.exe'],
    ['penv', 'Scripts', 'pio.exe'],
  ];

  static Future<String?> _fromConfigured(String configured) async {
    final type = await FileSystemEntity.type(configured, followLinks: true);
    if (type == FileSystemEntityType.file) {
      return p.normalize(configured);
    }
    if (type == FileSystemEntityType.directory) {
      for (final parts in _insideDirectory) {
        final candidate = p.joinAll([configured, ...parts]);
        if (await File(candidate).exists()) return p.normalize(candidate);
      }
      return p.normalize(
        p.join(configured, Platform.isWindows ? 'pio.exe' : 'pio'),
      );
    }
    return null;
  }

  static String _prepare(String? raw, String home) {
    var value = raw?.trim() ?? '';
    if (value.length >= 2) {
      final quote = value[0];
      if ((quote == '"' || quote == "'") && value.endsWith(quote)) {
        value = value.substring(1, value.length - 1).trim();
      }
    }
    if (home.isEmpty) return value;
    if (value == '~') return home;
    if (value.startsWith('~/') || value.startsWith(r'~\')) {
      return p.join(home, value.substring(2));
    }
    return value;
  }
}
