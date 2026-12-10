import 'dart:io';

import '../domain/coding_platformio.dart';
import '../domain/coding_terminal_shell.dart';

/// `pio device list --json-output`。ログインシェル経由。
/// [pioExecutable] が空ならコマンド名 `pio`（PATH）。パスがあればそれを使う。
abstract final class CodingPlatformioDevices {
  static Future<List<CodingPlatformioSerialPort>> list({
    String? pioExecutable,
  }) async {
    final launch = CodingPlatformio.loginLaunch(
      command: CodingPlatformio.deviceListCommand(
        pioExecutable: pioExecutable,
        operatingSystem: Platform.operatingSystem,
      ),
      operatingSystem: Platform.operatingSystem,
      shellExecutable: CodingTerminalShell.executable(),
    );
    if (launch == null) return const [];
    try {
      final result = await Process.run(launch.executable, launch.arguments);
      return CodingPlatformio.parseDeviceList('${result.stdout}');
    } catch (_) {
      return const [];
    }
  }
}
