import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_unsaved_backup.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_scan.dart';
import 'package:path/path.dart' as p;

void main() {
  test('相対パスの退避を書き、読むと消え、空ならフォルダも消える', () async {
    final root = await Directory.systemTemp.createTemp('lmcode-unsaved');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    final outsideName =
        'lmcode-unsaved-outside-${root.uri.pathSegments.where((s) => s.isNotEmpty).last}.txt';
    expect(
      CodingUnsavedBackup.filePath(
        workspaceRoot: root.path,
        innerRelative: '../$outsideName',
      ),
      isNull,
    );
    await CodingUnsavedBackup.write(
      workspaceRoot: root.path,
      innerRelative: '../$outsideName',
      content: 'nope',
    );
    expect(await File(p.join(root.parent.path, outsideName)).exists(), isFalse);

    await CodingUnsavedBackup.write(
      workspaceRoot: root.path,
      innerRelative: 'chapters/01.txt',
      content: '下書き',
    );
    expect(
      await CodingUnsavedBackup.read(
        workspaceRoot: root.path,
        innerRelative: 'chapters/01.txt',
      ),
      '下書き',
    );

    final hits = await CodingUnsavedBackup.list(root.path);
    expect(hits, hasLength(1));
    expect(hits.single.innerRelative, 'chapters/01.txt');
    expect(hits.single.content, '下書き');

    await CodingUnsavedBackup.move(
      workspaceRoot: root.path,
      fromInner: 'chapters/01.txt',
      toInner: 'chapters/02.txt',
    );
    expect(
      await CodingUnsavedBackup.read(
        workspaceRoot: root.path,
        innerRelative: 'chapters/01.txt',
      ),
      isNull,
    );
    expect(
      await CodingUnsavedBackup.read(
        workspaceRoot: root.path,
        innerRelative: 'chapters/02.txt',
      ),
      '下書き',
    );

    await CodingUnsavedBackup.delete(
      workspaceRoot: root.path,
      innerRelative: 'chapters/02.txt',
    );
    expect(
      await Directory(p.join(root.path, '.lmcode-unsaved')).exists(),
      isFalse,
    );
  });

  test('退避フォルダは隠し属性になり、索引とツリーに出ない', () async {
    final root = await Directory.systemTemp.createTemp('lmcode-unsaved-scan');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    await File(p.join(root.path, 'main.txt')).writeAsString('disk');
    await CodingUnsavedBackup.write(
      workspaceRoot: root.path,
      innerRelative: 'main.txt',
      content: 'unsaved',
    );

    final backupDir = Directory(p.join(root.path, '.lmcode-unsaved'));
    final backupFile = File(p.join(backupDir.path, 'main.txt'));
    expect(await backupFile.exists(), isTrue);
    if (Platform.isMacOS) {
      final dirFlags = await Process.run('stat', ['-f', '%Sf', backupDir.path]);
      final fileFlags = await Process.run('stat', [
        '-f',
        '%Sf',
        backupFile.path,
      ]);
      expect(dirFlags.stdout.toString(), contains('hidden'));
      expect(fileFlags.stdout.toString(), contains('hidden'));
    } else if (Platform.isWindows) {
      final listed = await Process.run('attrib', [backupFile.path]);
      expect(listed.stdout.toString(), contains('H'));
    }

    expect(
      CodingWorkspaceScan.isExcludedDirName(CodingUnsavedBackup.directoryName),
      isTrue,
    );
    final index = await CodingWorkspaceScan.scan(root.path);
    expect(index.relativeFiles, contains('main.txt'));
    expect(
      index.relativeFiles.any((path) => path.contains('.lmcode-unsaved')),
      isFalse,
    );
    expect(
      index.relativeDirectories.any((path) => path.contains('.lmcode-unsaved')),
      isFalse,
    );
    expect(
      index.relativeSkippedDirectories.any(
        (path) => path.contains('.lmcode-unsaved'),
      ),
      isFalse,
    );
    expect(
      index.relativeUnreadableFiles.any(
        (path) => path.contains('.lmcode-unsaved'),
      ),
      isFalse,
    );
    expect(index.treeText, isNot(contains('.lmcode-unsaved')));
  });

  test('git リポジトリでは info/exclude に退避フォルダを足す', () async {
    final root = await Directory.systemTemp.createTemp('lmcode-unsaved-git');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final init = await Process.run('git', [
      'init',
    ], workingDirectory: root.path);
    expect(init.exitCode, 0);

    await CodingUnsavedBackup.write(
      workspaceRoot: root.path,
      innerRelative: 'note.txt',
      content: 'a',
    );
    await CodingUnsavedBackup.write(
      workspaceRoot: root.path,
      innerRelative: 'note.txt',
      content: 'b',
    );

    final located = await Process.run('git', [
      'rev-parse',
      '--git-path',
      'info/exclude',
    ], workingDirectory: root.path);
    expect(located.exitCode, 0);
    final raw = located.stdout.toString().trim();
    final excludePath = p.isAbsolute(raw) ? raw : p.join(root.path, raw);
    final lines = await File(excludePath).readAsLines();
    expect(
      lines.where((line) => line.trim() == CodingUnsavedBackup.gitExcludeLine),
      hasLength(1),
    );
  });
}
