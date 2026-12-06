import 'dart:io';

import 'package:path/path.dart' as p;

/// 端末に入っている clangd を探す。同梱しない。
abstract final class CodingClangdResolver {
  static Future<String?> resolve() async {
    final fromPath = await _which('clangd');
    if (fromPath != null) return fromPath;
    if (Platform.isWindows) return null;
    for (final candidate in const [
      '/opt/homebrew/bin/clangd',
      '/usr/local/bin/clangd',
      '/usr/bin/clangd',
    ]) {
      if (await File(candidate).exists()) return candidate;
    }
    return null;
  }

  static Future<String?> _which(String name) async {
    try {
      final result = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        [name],
        runInShell: true,
      );
      if (result.exitCode != 0) return null;
      final line = (result.stdout as String)
          .split(RegExp(r'[\r\n]+'))
          .map((e) => e.trim())
          .firstWhere((e) => e.isNotEmpty, orElse: () => '');
      if (line.isEmpty) return null;
      final base = p.basename(line).toLowerCase();
      if (base != 'clangd' && base != 'clangd.exe') return null;
      if (!await File(line).exists()) return null;
      return p.normalize(line);
    } catch (_) {
      return null;
    }
  }
}
