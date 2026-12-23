import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_editor_file_kind.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_scan.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_session.dart';
import 'package:lmcode/features/coding_assist/domain/entities/coding_assist_entities.dart';

CodingWorkspaceFolder _folder(String root, {String label = 'app'}) {
  return CodingWorkspaceFolder(
    rootPath: root,
    label: label,
    index: CodingWorkspaceIndex(
      rootPath: root,
      rootLabel: label,
      relativeFiles: const ['lib/main.dart'],
      treeText: 'lib/',
      truncated: false,
      kind: CodingWorkspaceKind.flutter,
    ),
  );
}

void main() {
  test('png / jpg / jpeg だけを画像プレビュー対象にする', () {
    expect(codingIsPreviewImagePath('assets/icon.png'), isTrue);
    expect(codingIsPreviewImagePath('photo.JPG'), isTrue);
    expect(codingIsPreviewImagePath('a.jpeg'), isTrue);
    expect(codingIsPreviewImagePath('a.webp'), isFalse);
    expect(codingIsPreviewImagePath('a.gif'), isFalse);
    expect(codingIsPreviewImagePath('lib/main.dart'), isFalse);
  });

  test('絶対パスは外部タブ、相対パスはワークスペースタブ', () {
    expect(codingIsExternalTabPath('/tmp/notes.txt'), isTrue);
    expect(codingIsExternalTabPath('lib/main.dart'), isFalse);
  });

  test('ワークスペース内の絶対パスは相対パスへ写す', () {
    final folders = [_folder('/work/app')];
    expect(
      codingWorkspacePathForAbsolute(
        absolutePath: '/work/app/lib/main.dart',
        folders: folders,
      ),
      'lib/main.dart',
    );
    expect(
      codingWorkspacePathForAbsolute(
        absolutePath: '/tmp/notes.txt',
        folders: folders,
      ),
      isNull,
    );
  });

  test('ドロップはフォルダと画像を除外し、内外のファイルを分ける', () {
    final folders = [_folder('/work/app')];
    expect(
      codingPlanDroppedFile(
        rawPath: '/work/app/lib',
        exists: true,
        isDirectory: true,
        folders: folders,
      ).kind,
      CodingDroppedFileKind.directory,
    );
    expect(
      codingPlanDroppedFile(
        rawPath: '/work/app/icon.png',
        exists: true,
        isDirectory: false,
        folders: folders,
      ).kind,
      CodingDroppedFileKind.image,
    );
    final inside = codingPlanDroppedFile(
      rawPath: '/work/app/lib/main.dart',
      exists: true,
      isDirectory: false,
      folders: folders,
    );
    expect(inside.kind, CodingDroppedFileKind.workspace);
    expect(inside.workspacePath, 'lib/main.dart');
    final outside = codingPlanDroppedFile(
      rawPath: '/tmp/notes.txt',
      exists: true,
      isDirectory: false,
      folders: folders,
    );
    expect(outside.kind, CodingDroppedFileKind.external);
    expect(
      codingPlanDroppedFile(
        rawPath: '/missing.txt',
        exists: false,
        isDirectory: false,
        folders: folders,
      ).kind,
      CodingDroppedFileKind.missing,
    );
  });

  test('画像タブは copyWith でもプレビューのまま残る', () {
    const tab = CodingOpenTab(
      relativePath: 'icon.png',
      content: '',
      imagePreview: true,
    );
    expect(tab.copyWith(dirty: false).imagePreview, isTrue);
    expect(tab.copyWith(relativePath: 'other.png').imagePreview, isTrue);
  });
}
