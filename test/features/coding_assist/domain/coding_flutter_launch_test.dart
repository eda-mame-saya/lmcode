import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_flutter_launch.dart';
import 'package:path/path.dart' as p;

void main() {
  test('JSONC のコメントと末尾カンマを読んで Dart launch だけ残す', () {
    const source = r'''
{
    // header comment
    "version": "0.2.0",
    "configurations": [
        {
            "name": "development (debug) · macOS",
            "request": "launch",
            "type": "dart",
            "program": "lib/main.dart",
            "flutterMode": "debug",
            "deviceId": "macos",
            "toolArgs": [
                "--dart-define=BUILD_ENV=development",
            ],
        },
        {
            "name": "attach",
            "request": "attach",
            "type": "dart"
        },
        {
            "name": "node",
            "request": "launch",
            "type": "node"
        },
        /* block
           comment */
        {
            "name": "staging (release) · iPhone",
            "request": "launch",
            "type": "dart",
            "program": "lib/main_staging.dart",
            "flutterMode": "release",
            "deviceId": "iPhone",
            "args": ["--trace"]
        },
    ]
}
''';
    final catalog = CodingFlutterLaunchCatalog.parse(source);
    expect(catalog.parseError, isFalse);
    expect(catalog.configs, hasLength(2));

    final debugMac = catalog.configs.first;
    expect(debugMac.name, 'development (debug) · macOS');
    expect(debugMac.deviceId, 'macos');
    expect(debugMac.flutterMode, 'debug');
    expect(debugMac.hasCustomTarget, isFalse);
    expect(debugMac.supportsHotReload, isTrue);
    expect(
      debugMac.toFlutterRunCommand(operatingSystem: 'macos'),
      'flutter run -d macos --dart-define=BUILD_ENV=development',
    );

    final release = catalog.configs.last;
    expect(release.supportsHotReload, isFalse);
    expect(
      release.toFlutterRunCommand(operatingSystem: 'macos'),
      'flutter run --release -d iPhone -t lib/main_staging.dart -- --trace',
    );
  });

  test('文字列内の // はコメントにしない', () {
    const source = '''
{
  "configurations": [
    {
      "name": "https://example.com",
      "request": "launch",
      "type": "dart",
      "toolArgs": ["--dart-define=URL=https://example.com"]
    }
  ]
}
''';
    final catalog = CodingFlutterLaunchCatalog.parse(source);
    expect(catalog.parseError, isFalse);
    expect(catalog.configs.single.name, 'https://example.com');
    expect(
      catalog.configs.single.toFlutterRunCommand(operatingSystem: 'macos'),
      'flutter run --dart-define=URL=https://example.com',
    );
  });

  test('壊れた JSON と空構成は fallback', () {
    expect(CodingFlutterLaunchCatalog.parse('{').parseError, isTrue);
    expect(
      CodingFlutterLaunchCatalog.parse('{').configs.single.name,
      'flutter run',
    );
    expect(
      CodingFlutterLaunchCatalog.parse(
        '{"configurations":[]}',
      ).configs.single.name,
      'flutter run',
    );
    expect(
      CodingFlutterLaunchConfig.fallback.toFlutterRunCommand(
        operatingSystem: 'macos',
      ),
      'flutter run',
    );
  });

  test('profile と空白を含む引数をクォートする', () {
    const config = CodingFlutterLaunchConfig(
      name: 'profile',
      flutterMode: 'profile',
      deviceId: 'iPhone 16',
      toolArgs: ['--dart-define=FOO=bar baz'],
      program: 'lib/entry file.dart',
    );
    expect(
      config.toFlutterRunCommand(operatingSystem: 'macos'),
      "flutter run --profile -d 'iPhone 16' '--dart-define=FOO=bar baz' "
      "-t 'lib/entry file.dart'",
    );
    expect(
      config.toFlutterRunCommand(operatingSystem: 'windows'),
      'flutter run --profile -d "iPhone 16" "--dart-define=FOO=bar baz" '
      '-t "lib/entry file.dart"',
    );
  });

  test('launch.json が無い WS は fallback', () async {
    final dir = await Directory.systemTemp.createTemp('lmcode_launch_');
    addTearDown(() => dir.delete(recursive: true));
    final catalog = await CodingFlutterLaunchCatalog.loadFromWorkspace(
      dir.path,
    );
    expect(catalog.parseError, isFalse);
    expect(catalog.configs.single.name, 'flutter run');
  });

  test('WS の launch.json を読む', () async {
    final dir = await Directory.systemTemp.createTemp('lmcode_launch_');
    addTearDown(() => dir.delete(recursive: true));
    final vscode = Directory(p.join(dir.path, '.vscode'));
    await vscode.create();
    await File(p.join(vscode.path, 'launch.json')).writeAsString('''
{
  "configurations": [
    {
      "name": "from disk",
      "type": "dart",
      "request": "launch",
      "deviceId": "macos"
    }
  ]
}
''');
    final catalog = await CodingFlutterLaunchCatalog.loadFromWorkspace(
      dir.path,
    );
    expect(catalog.configs.single.name, 'from disk');
    expect(
      catalog.configs.single.toFlutterRunCommand(operatingSystem: 'macos'),
      'flutter run -d macos',
    );
  });
}
