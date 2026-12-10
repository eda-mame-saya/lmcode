import 'dart:convert';

import 'package:path/path.dart' as p;

/// PlatformIO の `platformio.ini` と、ターミナルへ送るコマンド。
abstract final class CodingPlatformio {
  static const iniFileName = 'platformio.ini';
  static const compileCommandsName = 'compile_commands.json';

  static final _envName = RegExp(r'^[A-Za-z0-9_-]+$');

  /// `pio device list` が返すパス（`/dev/cu...`、`COM3`）。
  static final _portName = RegExp(r'^[A-Za-z0-9_./:+\\-]+$');

  static bool envNameOk(String name) => _envName.hasMatch(name);

  static bool portOk(String port) => _portName.hasMatch(port.trim());

  /// `[env:名前]` をビルド対象にする。`board` / `platform` は表示用。
  /// `extends` の先にリテラルがあればそれを使う。`${...}` は展開しない。
  static CodingPlatformioProject parse(String text) {
    final sections = <String, Map<String, String>>{};
    final order = <String>[];
    String? section;
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith(';') || line.startsWith('#')) {
        continue;
      }
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1).trim();
        sections.putIfAbsent(section, () => {});
        if (!order.contains(section)) order.add(section);
        continue;
      }
      if (section == null) continue;
      final eq = line.indexOf('=');
      if (eq < 0) continue;
      final key = line.substring(0, eq).trim();
      if (key.isEmpty) continue;
      final value = _unquote(_stripInlineComment(line.substring(eq + 1)));
      sections[section]![key] = value;
    }

    final envs = <CodingPlatformioEnv>[];
    for (final name in order) {
      if (!name.startsWith('env:')) continue;
      final envName = name.substring(4).trim();
      if (!envNameOk(envName)) continue;
      if (envs.any((env) => env.name == envName)) continue;
      envs.add(
        CodingPlatformioEnv(
          name: envName,
          board: _inherited(sections, name, 'board'),
          platform: _inherited(sections, name, 'platform'),
        ),
      );
    }

    final defaults = <String>[];
    final rawDefaults = sections['platformio']?['default_envs'] ?? '';
    for (final part in rawDefaults.split(',')) {
      final name = part.trim();
      if (envNameOk(name) && !defaults.contains(name)) defaults.add(name);
    }
    String? initial;
    for (final name in defaults) {
      if (envs.any((env) => env.name == name)) {
        initial = name;
        break;
      }
    }
    initial ??= envs.isEmpty ? null : envs.first.name;
    return CodingPlatformioProject(envs: envs, initialEnv: initial);
  }

  /// 自分の値、無ければ `extends` の先頭から辿る。循環は打ち切る。
  static String? _inherited(
    Map<String, Map<String, String>> sections,
    String start,
    String key,
  ) {
    final seen = <String>{};
    var current = start;
    while (seen.add(current)) {
      final own = _literal(sections[current]?[key]);
      if (own != null) return own;
      final raw = sections[current]?['extends'];
      if (raw == null || raw.trim().isEmpty) return null;
      final nextName = raw.split(',').first.trim();
      if (nextName.isEmpty) return null;
      if (sections.containsKey(nextName)) {
        current = nextName;
      } else if (sections.containsKey('env:$nextName')) {
        current = 'env:$nextName';
      } else {
        return null;
      }
    }
    return null;
  }

  static String? _literal(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.contains(r'${')) return null;
    return trimmed;
  }

  static String _unquote(String value) {
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      return value.substring(1, value.length - 1).trim();
    }
    return value;
  }

  static String _stripInlineComment(String value) {
    final semi = value.indexOf(';');
    final hash = value.indexOf('#');
    var cut = value.length;
    if (semi >= 0) cut = semi;
    if (hash >= 0 && hash < cut) cut = hash;
    return value.substring(0, cut).trim();
  }

  /// JSON が無い、または ini より古い。
  static bool compileCommandsStale({
    required DateTime? commandsModified,
    required DateTime iniModified,
  }) {
    if (commandsModified == null) return true;
    return commandsModified.isBefore(iniModified);
  }

  /// `.c` は c。PlatformIO のヘッダは C++ として開く。
  static String? languageIdForPath(String path) {
    return switch (p.extension(path).toLowerCase()) {
      '.c' => 'c',
      '.h' || '.hpp' || '.hh' || '.cpp' || '.cc' || '.cxx' => 'cpp',
      _ => null,
    };
  }

  /// `~/.platformio/packages/toolchain-*/bin/*`
  static String queryDriverGlob(String homeDir) {
    final packages = p
        .join(homeDir, '.platformio', 'packages')
        .replaceAll('\\', '/');
    return '$packages/toolchain-*/bin/*';
  }

  static bool stopsSerialBefore(CodingPlatformioAction action) =>
      action == CodingPlatformioAction.upload;

  /// 空なら `pio`（ログインシェルの PATH）。パスがあればシェル向けに引用する。
  static String executableToken(
    String? pioExecutable, {
    String operatingSystem = 'macos',
  }) {
    final raw = pioExecutable?.trim() ?? '';
    if (raw.isEmpty) return 'pio';
    if (operatingSystem == 'windows') {
      final escaped = raw.replaceAll("'", "''");
      return "& '$escaped'";
    }
    return _posixQuote(raw);
  }

  static String? buildCommand(
    String env, {
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    if (!envNameOk(env)) return null;
    final pio = executableToken(
      pioExecutable,
      operatingSystem: operatingSystem,
    );
    return '$pio run -e $env';
  }

  static String? uploadCommand(
    String env, {
    String? port,
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    if (!envNameOk(env)) return null;
    final pio = executableToken(
      pioExecutable,
      operatingSystem: operatingSystem,
    );
    final base = '$pio run -e $env -t upload';
    final flag = _portFlag('--upload-port', port);
    if (port != null && port.trim().isNotEmpty && flag == null) return null;
    return flag == null ? base : '$base $flag';
  }

  static String? compiledbCommand(
    String env, {
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    if (!envNameOk(env)) return null;
    final pio = executableToken(
      pioExecutable,
      operatingSystem: operatingSystem,
    );
    return '$pio run -e $env -t compiledb';
  }

  static String? compiledbShellCommand({
    required String env,
    required String workingDirectory,
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    final inner = compiledbCommand(
      env,
      pioExecutable: pioExecutable,
      operatingSystem: operatingSystem,
    );
    if (inner == null) return null;
    if (operatingSystem == 'windows') {
      return '${_windowsCd(workingDirectory)}; $inner';
    }
    return 'cd ${_posixQuote(workingDirectory)} && $inner';
  }

  /// ログインシェルがホームへ戻しても、モニタはプロジェクトで起動する。
  static String? monitorCommand({
    required String env,
    required String workingDirectory,
    String? port,
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    if (!envNameOk(env)) return null;
    final flag = _portFlag('--port', port);
    if (port != null && port.trim().isNotEmpty && flag == null) return null;
    final pio = executableToken(
      pioExecutable,
      operatingSystem: operatingSystem,
    );
    final args = flag == null
        ? '$pio device monitor -e $env'
        : '$pio device monitor -e $env $flag';
    if (operatingSystem == 'windows') {
      return '${_windowsCd(workingDirectory)}; $args';
    }
    return 'cd ${_posixQuote(workingDirectory)} && exec $args';
  }

  static String deviceListCommand({
    String? pioExecutable,
    String operatingSystem = 'macos',
  }) {
    final pio = executableToken(
      pioExecutable,
      operatingSystem: operatingSystem,
    );
    return '$pio device list --json-output';
  }

  /// 空や null は自動（フラグを付けない）。不正な文字は null。
  static String? _portFlag(String flag, String? port) {
    if (port == null) return null;
    final trimmed = port.trim();
    if (trimmed.isEmpty) return null;
    if (!portOk(trimmed)) return null;
    return '$flag $trimmed';
  }

  /// `pio device list --json-output` の標準出力。先頭のログは捨てる。
  static List<CodingPlatformioSerialPort> parseDeviceList(String stdout) {
    final start = stdout.indexOf('[');
    final end = stdout.lastIndexOf(']');
    if (start < 0 || end <= start) return const [];
    Object? decoded;
    try {
      decoded = jsonDecode(stdout.substring(start, end + 1));
    } catch (_) {
      return const [];
    }
    if (decoded is! List) return const [];
    final out = <CodingPlatformioSerialPort>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final port = '${item['port'] ?? ''}'.trim();
      if (!portOk(port)) continue;
      if (out.any((entry) => entry.port == port)) continue;
      out.add(
        CodingPlatformioSerialPort(
          port: port,
          description: _displayField(item['description']),
          hwid: _displayField(item['hwid']),
        ),
      );
    }
    return out;
  }

  static String? _displayField(Object? raw) {
    final text = '$raw'.trim();
    if (text.isEmpty || text.toLowerCase() == 'n/a' || text == 'null') {
      return null;
    }
    return text;
  }

  static CodingPlatformioLaunch? loginLaunch({
    required String command,
    required String operatingSystem,
    required String shellExecutable,
  }) {
    if (command.trim().isEmpty || shellExecutable.trim().isEmpty) return null;
    if (operatingSystem == 'windows') {
      return CodingPlatformioLaunch(
        executable: shellExecutable,
        arguments: ['-NoProfile', '-Command', command],
      );
    }
    return CodingPlatformioLaunch(
      executable: shellExecutable,
      arguments: ['-l', '-c', command],
    );
  }

  static String _posixQuote(String path) =>
      "'${path.replaceAll("'", "'\\''")}'";

  static String _windowsCd(String path) {
    final escaped = path.replaceAll("'", "''");
    return "Set-Location -LiteralPath '$escaped'";
  }
}

enum CodingPlatformioAction { build, upload }

/// `pio device list` の1件。選択の「自動」はポートを渡さないこと（この型ではない）。
final class CodingPlatformioSerialPort {
  const CodingPlatformioSerialPort({
    required this.port,
    this.description,
    this.hwid,
  });

  final String port;
  final String? description;
  final String? hwid;

  String get menuDetail {
    final parts = <String>[?description, ?hwid];
    return parts.join(' · ');
  }
}

final class CodingPlatformioEnv {
  const CodingPlatformioEnv({
    required this.name,
    this.board,
    this.platform,
  });

  final String name;
  final String? board;
  final String? platform;

  /// ヘッダに出す短い名前。ボードが env 名と違うときだけ足す。
  String get headerLabel {
    final extra = board ?? platform;
    if (extra == null || extra.isEmpty || extra == name) return name;
    return '$name · $extra';
  }

  /// メニューの2行目。platform と board。
  String get menuDetail {
    final parts = <String>[
      if (platform != null && platform!.isNotEmpty) platform!,
      if (board != null && board!.isNotEmpty && board != platform) board!,
    ];
    return parts.join(' / ');
  }
}

final class CodingPlatformioProject {
  const CodingPlatformioProject({
    required this.envs,
    required this.initialEnv,
  });

  static const empty = CodingPlatformioProject(
    envs: <CodingPlatformioEnv>[],
    initialEnv: null,
  );

  final List<CodingPlatformioEnv> envs;
  final String? initialEnv;

  bool get hasEnv => initialEnv != null && envs.isNotEmpty;

  bool containsEnv(String name) => envs.any((env) => env.name == name);

  CodingPlatformioEnv? envNamed(String? name) {
    if (name == null) return null;
    for (final env in envs) {
      if (env.name == name) return env;
    }
    return null;
  }
}

final class CodingPlatformioLaunch {
  const CodingPlatformioLaunch({
    required this.executable,
    required this.arguments,
  });

  final String executable;
  final List<String> arguments;
}
