import 'dart:io';

import '../domain/coding_platformio.dart';
import '../domain/coding_terminal_shell.dart';

/// `pio device list --json-output`。ログインシェル経由（PATH は端末と同じ）。
abstract final class CodingPlatformioDevices {
  static Future<List<CodingPlatformioSerialPort>> list() async {
    final launch = CodingPlatformio.loginLaunch(
      command: 'pio device list --json-output',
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
