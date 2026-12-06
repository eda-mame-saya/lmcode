import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_scan.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_session.dart';

CodingWorkspaceFolder _folder(String root, {String label = ''}) {
  return CodingWorkspaceFolder(
    rootPath: root,
    label: label,
    index: CodingWorkspaceIndex(
      rootPath: root,
      rootLabel: root.split('/').last,
      relativeFiles: const ['lib/main.dart'],
      treeText: 'lib/',
      truncated: false,
      kind: CodingWorkspaceKind.flutter,
    ),
  );
}

void main() {
  test('表示名はフォルダ名。衝突したら親を足し、それでも重なれば番号を足す', () {
    final used = <String>{};
    expect(CodingWorkspaceSession.labelFor('/work/app', used), 'app');
    used.add('app');
    expect(CodingWorkspaceSession.labelFor('/work/app', used), 'work/app');
    used.add('work/app');
    expect(CodingWorkspaceSession.labelFor('/work/app', used), 'app (2)');
  });

  test('同じパス・入れ子・上限は追加できない', () {
    final existing = [_folder('/work/flutter_app', label: 'flutter_app')];
    expect(
      CodingWorkspaceSession.rejection(
        existing: existing,
        candidate: '/work/flutter_app',
      ),
      'すでに開いています',
    );
    expect(
      CodingWorkspaceSession.rejection(
        existing: existing,
        candidate: '/work/flutter_app/ios',
      ),
      contains('追加できません'),
    );
    expect(
      CodingWorkspaceSession.rejection(existing: existing, candidate: '/work'),
      contains('追加できません'),
    );
    expect(
      CodingWorkspaceSession.rejection(
        existing: existing,
        candidate: '/work/other',
      ),
      isNull,
    );
    final full = List.generate(
      CodingWorkspaceSession.maxFolders,
      (i) => _folder('/work/p$i', label: 'p$i'),
    );
    expect(
      CodingWorkspaceSession.rejection(
        existing: full,
        candidate: '/work/extra',
      ),
      contains('8件'),
    );
  });

  test('フォルダが1つのときは接頭辞を付けない', () {
    final folders = [_folder('/work/app', label: 'app')];
    expect(
      CodingWorkspaceSession.qualify(folders, folders.first, 'lib/main.dart'),
      'lib/main.dart',
    );
    final located = CodingWorkspaceSession.locate(
      folders: folders,
      workspacePath: 'lib/main.dart',
    );
    expect(located?.innerRelative, 'lib/main.dart');
    expect(located?.rootPath, '/work/app');
  });

  test('2件以上は表示名を接頭辞にし、外すと戻る', () {
    final folders = CodingWorkspaceSession.assignLabels([
      _folder('/work/flutter_app'),
      _folder('/work/other_app'),
    ]);
    expect(folders.map((f) => f.label).toList(), ['flutter_app', 'other_app']);
    final path = CodingWorkspaceSession.qualify(
      folders,
      folders[1],
      'lib/main.dart',
    );
    expect(path, 'other_app/lib/main.dart');
    final located = CodingWorkspaceSession.locate(
      folders: folders,
      workspacePath: path,
    );
    expect(located?.folder.label, 'other_app');
    expect(located?.innerRelative, 'lib/main.dart');
    expect(
      CodingWorkspaceSession.addPrefix('flutter_app', 'lib/main.dart'),
      'flutter_app/lib/main.dart',
    );
    expect(
      CodingWorkspaceSession.addPrefix('MyApp', 'MyApp/ContentView.swift'),
      'MyApp/MyApp/ContentView.swift',
    );
    expect(
      CodingWorkspaceSession.removePrefix(
        'flutter_app',
        'flutter_app/lib/main.dart',
      ),
      'lib/main.dart',
    );
    expect(
      CodingWorkspaceSession.locate(
        folders: folders,
        workspacePath: 'missing/lib/main.dart',
      ),
      isNull,
    );
  });

  test('長い表示名を先に解決する', () {
    final short = _folder('/work/app', label: 'app');
    final nested = _folder('/other/app', label: 'work/app');
    final located = CodingWorkspaceSession.locate(
      folders: [short, nested],
      workspacePath: 'work/app/lib/main.dart',
    );
    expect(located?.folder.rootPath, '/other/app');
    expect(located?.innerRelative, 'lib/main.dart');
  });

  test('接頭辞が重なる表示名は長い方を所有し、無いときはアンカーに寄せる', () {
    final folders = [
      _folder('/work/app', label: 'app'),
      _folder('/work/client', label: 'work'),
      _folder('/other/work/app', label: 'work/app'),
    ];
    expect(
      CodingWorkspaceSession.owningLabel(
        folders.map((folder) => folder.label),
        'work/app/lib/main.dart',
      ),
      'work/app',
    );
    expect(
      CodingWorkspaceSession.owningLabel(
        folders.map((folder) => folder.label),
        'work/lib/main.dart',
      ),
      'work',
    );
    final fallback = CodingWorkspaceSession.resolveLocation(
      folders: folders,
      workspacePath: 'lib/main.dart',
    );
    expect(fallback?.folder.label, 'app');
    expect(fallback?.innerRelative, 'lib/main.dart');
    expect(
      CodingWorkspaceSession.canonicalize(
        folders: folders,
        raw: 'lib/main.dart',
      ),
      'app/lib/main.dart',
    );
  });
}
