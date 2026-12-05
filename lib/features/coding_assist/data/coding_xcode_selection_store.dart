import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../drive/domain/drive_system_folders.dart';

/// ワークスペースごとに最後に使った Xcode スキームを覚える。
///
/// プロジェクト内には書かない。`LMCode/coding_assist/xcode_selection.json`。
class CodingXcodeSelectionStore {
  CodingXcodeSelectionStore({this.directoryOverride});

  /// テスト用。このディレクトリ直下に JSON を書く。
  final String? directoryOverride;

  Future<String?> readScheme(String workspaceRoot) async {
    final key = _key(workspaceRoot);
    if (key.isEmpty) return null;
    final map = await _read();
    final value = map[key];
    if (value is! String) return null;
    final scheme = value.trim();
    return scheme.isEmpty ? null : scheme;
  }

  Future<void> writeScheme(String workspaceRoot, String scheme) async {
    final key = _key(workspaceRoot);
    final name = scheme.trim();
    if (key.isEmpty || name.isEmpty) return;
    final map = await _read();
    map[key] = name;
    final file = await _file();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(map));
  }

  String _key(String workspaceRoot) => p.normalize(workspaceRoot.trim());

  Future<Map<String, dynamic>> _read() async {
    final file = await _file();
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  Future<File> _file() async {
    final override = directoryOverride?.trim();
    final Directory dir;
    if (override != null && override.isNotEmpty) {
      dir = Directory(override);
    } else {
      final home = (Platform.environment['HOME'] ??
              Platform.environment['USERPROFILE'])
          ?.trim();
      final base = (home == null || home.isEmpty)
          ? Directory.systemTemp.path
          : p.join(home, 'Documents', 'LMCode', DriveSystemFolders.codingAssist);
      dir = Directory(base);
    }
    if (!await dir.exists()) await dir.create(recursive: true);
    return File(p.join(dir.path, 'xcode_selection.json'));
  }
}
