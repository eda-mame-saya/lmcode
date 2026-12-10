import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/coding_platformio.dart';
import '../domain/coding_terminal_shell.dart';

/// `pio run -t compiledb` をログインシェルで実行する。PTY には流さない。
abstract final class CodingPlatformioCompiledb {
  static Future<bool> isStale(String workspaceRoot) async {
    final ini = File(p.join(workspaceRoot, CodingPlatformio.iniFileName));
    final commands = File(
      p.join(workspaceRoot, CodingPlatformio.compileCommandsName),
    );
    if (!await ini.exists()) return true;
    DateTime? commandsModified;
    if (await commands.exists()) {
      commandsModified = (await commands.stat()).modified;
    }
    final iniModified = (await ini.stat()).modified;
    return CodingPlatformio.compileCommandsStale(
      commandsModified: commandsModified,
      iniModified: iniModified,
    );
  }

  static Future<Process?> start({
    required String workspaceRoot,
    required String env,
    String? pioExecutable,
  }) async {
    final command = CodingPlatformio.compiledbShellCommand(
      env: env,
      workingDirectory: workspaceRoot,
      pioExecutable: pioExecutable,
      operatingSystem: Platform.operatingSystem,
    );
    if (command == null) return null;
    final launch = CodingPlatformio.loginLaunch(
      command: command,
      operatingSystem: Platform.operatingSystem,
      shellExecutable: CodingTerminalShell.executable(),
    );
    if (launch == null) return null;
    return Process.start(
      launch.executable,
      launch.arguments,
      workingDirectory: workspaceRoot,
    );
  }
}
