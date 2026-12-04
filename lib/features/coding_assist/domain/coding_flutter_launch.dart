import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// VS Code `launch.json` の Dart/Flutter 構成 1 件。
class CodingFlutterLaunchConfig {
  const CodingFlutterLaunchConfig({
    required this.name,
    this.deviceId,
    this.flutterMode = 'debug',
    this.program,
    this.toolArgs = const [],
    this.args = const [],
  });

  /// `launch.json` が無い／Dart の launch 構成が無いときの既定。
  static const fallback = CodingFlutterLaunchConfig(name: 'flutter run');

  final String name;
  final String? deviceId;

  /// `debug` / `profile` / `release`。
  final String flutterMode;
  final String? program;
  final List<String> toolArgs;
  final List<String> args;

  bool get supportsHotReload => flutterMode != 'release';

  bool get hasCustomTarget {
    final raw = program?.trim() ?? '';
    if (raw.isEmpty) return false;
    return raw.replaceAll('\\', '/') != 'lib/main.dart';
  }

  /// 対話シェルへ流す 1 行（末尾改行なし）。
  String toFlutterRunCommand({String? operatingSystem}) {
    final windows = (operatingSystem ?? Platform.operatingSystem) == 'windows';
    final parts = <String>['flutter', 'run'];
    switch (flutterMode) {
      case 'release':
        parts.add('--release');
      case 'profile':
        parts.add('--profile');
    }
    final id = deviceId?.trim();
    if (id != null && id.isNotEmpty) {
      parts.add('-d');
      parts.add(shellEscape(id, windows: windows));
    }
    for (final arg in toolArgs) {
      final t = arg.trim();
      if (t.isEmpty) continue;
      parts.add(shellEscape(t, windows: windows));
    }
    if (hasCustomTarget) {
      parts.add('-t');
      parts.add(shellEscape(program!.trim(), windows: windows));
    }
    if (args.isNotEmpty) {
      parts.add('--');
      for (final arg in args) {
        parts.add(shellEscape(arg, windows: windows));
      }
    }
    return parts.join(' ');
  }

  static String shellEscape(String value, {required bool windows}) {
    if (value.isEmpty) return windows ? '""' : "''";
    final needsQuote = RegExp(r'''[\s"'\\$`&;|*?<>()]''').hasMatch(value);
    if (!needsQuote) return value;
    if (windows) {
      return '"${value.replaceAll('"', '\\"')}"';
    }
    return "'${value.replaceAll("'", "'\\''")}'";
  }
}

/// WS の `.vscode/launch.json` から拾った構成一覧。
class CodingFlutterLaunchCatalog {
  const CodingFlutterLaunchCatalog({
    required this.configs,
    this.parseError = false,
  });

  final List<CodingFlutterLaunchConfig> configs;
  final bool parseError;

  static const fallback = CodingFlutterLaunchCatalog(
    configs: [CodingFlutterLaunchConfig.fallback],
  );

  static Future<CodingFlutterLaunchCatalog> loadFromWorkspace(
    String rootPath,
  ) async {
    final file = File(p.join(rootPath, '.vscode', 'launch.json'));
    try {
      if (!await file.exists()) return fallback;
      return parse(await file.readAsString());
    } catch (_) {
      return const CodingFlutterLaunchCatalog(
        configs: [CodingFlutterLaunchConfig.fallback],
        parseError: true,
      );
    }
  }

  /// JSONC（`//` / `/* */`・末尾カンマ）を許して構成を取る。
  static CodingFlutterLaunchCatalog parse(String source) {
    Object? decoded;
    try {
      decoded = jsonDecode(codingJsoncToJson(source));
    } catch (_) {
      return const CodingFlutterLaunchCatalog(
        configs: [CodingFlutterLaunchConfig.fallback],
        parseError: true,
      );
    }
    if (decoded is! Map) {
      return const CodingFlutterLaunchCatalog(
        configs: [CodingFlutterLaunchConfig.fallback],
        parseError: true,
      );
    }
    final raw = decoded['configurations'];
    if (raw is! List) return fallback;
    final configs = <CodingFlutterLaunchConfig>[
      for (final item in raw)
        if (item is Map) ?_parseConfig(item),
    ];
    if (configs.isEmpty) return fallback;
    return CodingFlutterLaunchCatalog(configs: configs);
  }

  static CodingFlutterLaunchConfig? _parseConfig(Map json) {
    final type = '${json['type'] ?? ''}'.trim().toLowerCase();
    if (type != 'dart') return null;
    final request = '${json['request'] ?? 'launch'}'.trim().toLowerCase();
    if (request != 'launch') return null;
    final name = '${json['name'] ?? ''}'.trim();
    if (name.isEmpty) return null;
    final mode = '${json['flutterMode'] ?? 'debug'}'.trim().toLowerCase();
    final flutterMode = switch (mode) {
      'release' || 'profile' => mode,
      _ => 'debug',
    };
    final deviceId = '${json['deviceId'] ?? ''}'.trim();
    final program = '${json['program'] ?? ''}'.trim();
    return CodingFlutterLaunchConfig(
      name: name,
      deviceId: deviceId.isEmpty ? null : deviceId,
      flutterMode: flutterMode,
      program: program.isEmpty ? null : program,
      toolArgs: _stringList(json['toolArgs']),
      args: _stringList(json['args']),
    );
  }

  static List<String> _stringList(Object? value) {
    if (value is List) {
      return [
        for (final e in value)
          if ('$e'.isNotEmpty) '$e',
      ];
    }
    if (value is String && value.trim().isNotEmpty) {
      return [value];
    }
    return const [];
  }
}

/// VS Code JSONC を `jsonDecode` 可能な JSON にする。
String codingJsoncToJson(String source) {
  return _stripTrailingCommas(_stripComments(source));
}

String _stripComments(String source) {
  final out = StringBuffer();
  var i = 0;
  var inString = false;
  var escaped = false;
  while (i < source.length) {
    final c = source[i];
    if (inString) {
      out.write(c);
      if (escaped) {
        escaped = false;
      } else if (c == '\\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      i++;
      continue;
    }
    if (c == '"') {
      inString = true;
      out.write(c);
      i++;
      continue;
    }
    if (c == '/' && i + 1 < source.length) {
      final next = source[i + 1];
      if (next == '/') {
        i += 2;
        while (i < source.length && source[i] != '\n') {
          i++;
        }
        continue;
      }
      if (next == '*') {
        i += 2;
        while (i + 1 < source.length &&
            !(source[i] == '*' && source[i + 1] == '/')) {
          i++;
        }
        i = i + 1 < source.length ? i + 2 : source.length;
        continue;
      }
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

String _stripTrailingCommas(String source) {
  final out = StringBuffer();
  var inString = false;
  var escaped = false;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (inString) {
      out.write(c);
      if (escaped) {
        escaped = false;
      } else if (c == '\\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
      out.write(c);
      continue;
    }
    if (c == ',') {
      var j = i + 1;
      while (j < source.length && _isJsonWs(source.codeUnitAt(j))) {
        j++;
      }
      if (j < source.length && (source[j] == '}' || source[j] == ']')) {
        continue;
      }
    }
    out.write(c);
  }
  return out.toString();
}

bool _isJsonWs(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0a || unit == 0x0d;
