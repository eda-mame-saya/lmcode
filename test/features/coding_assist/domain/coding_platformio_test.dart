import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_platformio.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';

void main() {
  group('種別', () {
    test('ルートの platformio.ini は PlatformIO', () {
      expect(
        CodingWorkspaceKindDetect.fromLists(
          relativeFiles: const ['platformio.ini', 'src/main.cpp'],
          relativeDirectories: const ['src'],
        ),
        CodingWorkspaceKind.platformio,
      );
    });

    test('pubspec.yaml があるフォルダは Flutter のまま', () {
      expect(
        CodingWorkspaceKindDetect.fromLists(
          relativeFiles: const ['pubspec.yaml', 'platformio.ini'],
          relativeDirectories: const [],
        ),
        CodingWorkspaceKind.flutter,
      );
    });

    test('platformio.ini は requirements.txt より優先する', () {
      expect(
        CodingWorkspaceKindDetect.fromLists(
          relativeFiles: const ['requirements.txt', 'platformio.ini'],
          relativeDirectories: const [],
        ),
        CodingWorkspaceKind.platformio,
      );
    });

    test('サブディレクトリの platformio.ini だけでは PlatformIO にしない', () {
      expect(
        CodingWorkspaceKindDetect.fromLists(
          relativeFiles: const ['lib/platformio.ini', 'main.py'],
          relativeDirectories: const ['lib'],
        ),
        CodingWorkspaceKind.python,
      );
    });

    test('fromRoot は直下の platformio.ini を見る', () async {
      final root = await Directory.systemTemp.createTemp('lmcode_pio');
      addTearDown(() => root.delete(recursive: true));
      await File('${root.path}/platformio.ini').writeAsString('[env:uno]\n');
      await File('${root.path}/requirements.txt').writeAsString('numpy\n');
      expect(
        await CodingWorkspaceKindDetect.fromRoot(root.path),
        CodingWorkspaceKind.platformio,
      );
    });
  });

  group('platformio.ini', () {
    test('コメントと default_envs と複数 env', () {
      final project = CodingPlatformio.parse('''
; comment
# also
[platformio]
default_envs = esp32dev, native

[env:esp32dev]
platform = espressif32

[env:native]
platform = native

[env:bad name]
platform = native
''');
      expect(project.envs.map((env) => env.name), ['esp32dev', 'native']);
      expect(project.envNamed('esp32dev')?.platform, 'espressif32');
      expect(project.initialEnv, 'esp32dev');
    });

    test('board と extends を表示用に取る', () {
      final project = CodingPlatformio.parse('''
[env:base]
platform = espressif32
board = esp32dev

[env:sensor]
extends = env:base
board = esp32-s3-devkitc-1

[env:quoted]
platform = "native"
''');
      expect(project.envNamed('sensor')?.platform, 'espressif32');
      expect(project.envNamed('sensor')?.board, 'esp32-s3-devkitc-1');
      expect(project.envNamed('sensor')?.headerLabel, 'sensor · esp32-s3-devkitc-1');
      expect(project.envNamed('sensor')?.menuDetail, 'espressif32 / esp32-s3-devkitc-1');
      expect(project.envNamed('quoted')?.platform, 'native');
      expect(project.envNamed('quoted')?.headerLabel, 'quoted · native');
    });

    test('default_envs が無いときは最初の env', () {
      final project = CodingPlatformio.parse('''
[env:second]
[env:first]
''');
      expect(project.initialEnv, 'second');
    });

    test('env が無い ini は解析できない', () {
      final project = CodingPlatformio.parse('[platformio]\n');
      expect(project.hasEnv, isFalse);
      expect(project.envs, isEmpty);
    });
  });

  group('コマンド', () {
    test('書き込みの前だけシリアルを止める', () {
      expect(
        CodingPlatformio.stopsSerialBefore(CodingPlatformioAction.upload),
        isTrue,
      );
      expect(
        CodingPlatformio.stopsSerialBefore(CodingPlatformioAction.build),
        isFalse,
      );
    });

    test('ポート未指定は自動、指定時だけフラグを付ける', () {
      expect(
        CodingPlatformio.uploadCommand('esp32dev'),
        'pio run -e esp32dev -t upload',
      );
      expect(
        CodingPlatformio.uploadCommand('esp32dev', port: '  '),
        'pio run -e esp32dev -t upload',
      );
      expect(
        CodingPlatformio.uploadCommand(
          'esp32dev',
          port: '/dev/cu.usbserial-0001',
        ),
        'pio run -e esp32dev -t upload --upload-port /dev/cu.usbserial-0001',
      );
      expect(CodingPlatformio.uploadCommand('esp32dev', port: 'bad port'), isNull);
      expect(
        CodingPlatformio.monitorCommand(
          env: 'esp32dev',
          workingDirectory: '/work',
          port: 'COM3',
        ),
        "cd '/work' && exec pio device monitor -e esp32dev --port COM3",
      );
    });

    test('device list の JSON からポートを取る', () {
      final ports = CodingPlatformio.parseDeviceList('''
Processing...
[{"port":"/dev/cu.usbserial-0001","description":"CP2102","hwid":"USB VID:PID=10C4:EA60"},{"port":"/dev/cu.Bluetooth-Incoming-Port","description":"n/a","hwid":"n/a"}]
''');
      expect(ports.map((port) => port.port), [
        '/dev/cu.usbserial-0001',
        '/dev/cu.Bluetooth-Incoming-Port',
      ]);
      expect(ports.first.description, 'CP2102');
      expect(ports.first.hwid, 'USB VID:PID=10C4:EA60');
      expect(ports.last.description, isNull);
      expect(ports.last.menuDetail, isEmpty);
    });

    test('ビルドと書き込みとモニタ', () {
      expect(CodingPlatformio.buildCommand('esp32dev'), 'pio run -e esp32dev');
      expect(
        CodingPlatformio.uploadCommand('esp32dev'),
        'pio run -e esp32dev -t upload',
      );
      expect(
        CodingPlatformio.monitorCommand(
          env: 'esp32dev',
          workingDirectory: "/tmp/board's",
        ),
        "cd '/tmp/board'\\''s' && exec pio device monitor -e esp32dev",
      );
      expect(CodingPlatformio.buildCommand('bad name'), isNull);
    });

    test('compiledb はログインシェル経由', () {
      final command = CodingPlatformio.compiledbShellCommand(
        env: 'uno',
        workingDirectory: '/work/app',
      );
      expect(command, "cd '/work/app' && pio run -e uno -t compiledb");
      final launch = CodingPlatformio.loginLaunch(
        command: command!,
        operatingSystem: 'macos',
        shellExecutable: '/bin/zsh',
      );
      expect(launch?.executable, '/bin/zsh');
      expect(launch?.arguments, ['-l', '-c', command]);
    });

    test('拡張子と query-driver', () {
      expect(CodingPlatformio.languageIdForPath('src/main.c'), 'c');
      expect(CodingPlatformio.languageIdForPath('src/main.cpp'), 'cpp');
      expect(CodingPlatformio.languageIdForPath('include/app.h'), 'cpp');
      expect(CodingPlatformio.languageIdForPath('src/main.ino'), isNull);
      expect(
        CodingPlatformio.compileCommandsStale(
          commandsModified: null,
          iniModified: DateTime.utc(2026, 1, 2),
        ),
        isTrue,
      );
      expect(
        CodingPlatformio.compileCommandsStale(
          commandsModified: DateTime.utc(2026, 1, 1),
          iniModified: DateTime.utc(2026, 1, 2),
        ),
        isTrue,
      );
      expect(
        CodingPlatformio.compileCommandsStale(
          commandsModified: DateTime.utc(2026, 1, 3),
          iniModified: DateTime.utc(2026, 1, 2),
        ),
        isFalse,
      );
      expect(
        CodingPlatformio.queryDriverGlob('/Users/me'),
        '/Users/me/.platformio/packages/toolchain-*/bin/*',
      );
    });

    test('表示名とパス例', () {
      expect(
        CodingWorkspaceKindDetect.displayLabel(CodingWorkspaceKind.platformio),
        'PlatformIO (C/C++)',
      );
      final samples = CodingWorkspaceKindDetect.samplesFor(
        CodingWorkspaceKind.platformio,
      );
      expect(samples.addFile, 'src/main.cpp');
      expect(samples.usesFlutterTests, isFalse);
      expect(
        CodingWorkspaceKindDetect.systemPrompt(
          CodingWorkspaceKind.platformio,
          applyCustom: false,
        ),
        contains('platformio.ini'),
      );
    });

    test('設定した pio は引用してコマンドに入れる', () {
      const pio = '/Users/me/.platformio/penv/bin/pio';
      expect(
        CodingPlatformio.buildCommand('esp32dev', pioExecutable: pio),
        "'$pio' run -e esp32dev",
      );
      expect(
        CodingPlatformio.uploadCommand('esp32dev', pioExecutable: pio),
        "'$pio' run -e esp32dev -t upload",
      );
      expect(
        CodingPlatformio.compiledbShellCommand(
          env: 'uno',
          workingDirectory: '/work/app',
          pioExecutable: pio,
        ),
        "cd '/work/app' && '$pio' run -e uno -t compiledb",
      );
      expect(
        CodingPlatformio.monitorCommand(
          env: 'esp32dev',
          workingDirectory: '/work',
          pioExecutable: pio,
        ),
        "cd '/work' && exec '$pio' device monitor -e esp32dev",
      );
      expect(
        CodingPlatformio.deviceListCommand(pioExecutable: pio),
        "'$pio' device list --json-output",
      );
      expect(
        CodingPlatformio.buildCommand(
          'esp32dev',
          pioExecutable: r'C:\Tools\pio.exe',
          operatingSystem: 'windows',
        ),
        r"& 'C:\Tools\pio.exe' run -e esp32dev",
      );
      expect(
        CodingPlatformio.buildCommand(
          'esp32dev',
          pioExecutable: "/tmp/o'pio",
        ),
        "'/tmp/o'\\''pio' run -e esp32dev",
      );
    });
  });
}
