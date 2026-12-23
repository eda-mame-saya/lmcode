import 'package:path/path.dart' as p;

import 'coding_workspace_session.dart';

/// ツリーから開いたとき画像プレビューする拡張子。
const codingPreviewImageExtensions = <String>{'png', 'jpg', 'jpeg'};

/// ツリーから開く画像プレビュー対象か。
bool codingIsPreviewImagePath(String path) {
  final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
  return codingPreviewImageExtensions.contains(ext);
}

/// ワークスペース外のドロップファイル。タブキーは絶対パス。
bool codingIsExternalTabPath(String path) {
  final normalized = path.replaceAll('\\', '/').trim();
  if (normalized.isEmpty) return false;
  return p.isAbsolute(normalized) || normalized.startsWith('/');
}

/// ドロップされた絶対パスを、開いているワークスペース内なら相対パスへ写す。
///
/// どのフォルダにも属さないときは null（外部ファイルとして開く）。
String? codingWorkspacePathForAbsolute({
  required String absolutePath,
  required List<CodingWorkspaceFolder> folders,
}) {
  if (folders.isEmpty) return null;
  final mapped = CodingWorkspaceSession.normalizeInput(
    absolutePath,
    folders: folders,
  );
  if (mapped.isEmpty || codingIsExternalTabPath(mapped)) return null;
  return mapped;
}

/// タブキーからディスク上の絶対パスを返す。
String? codingEditorAbsolutePath({
  required String tabPath,
  required List<CodingWorkspaceFolder> folders,
  String? workspaceRoot,
}) {
  if (codingIsExternalTabPath(tabPath)) {
    return p.normalize(tabPath);
  }
  return CodingWorkspaceSession.absolutePath(
    folders: folders,
    fallbackRoot: workspaceRoot,
    workspacePath: tabPath,
  );
}

/// ドロップ1件の扱い。
enum CodingDroppedFileKind { missing, directory, image, workspace, external }

final class CodingDroppedFilePlan {
  const CodingDroppedFilePlan({
    required this.kind,
    required this.absolutePath,
    this.workspacePath,
  });

  final CodingDroppedFileKind kind;
  final String absolutePath;
  final String? workspacePath;
}

/// ドロップされたパスを分類する。[isDirectory]／[exists] は呼び出し側で調べる。
CodingDroppedFilePlan codingPlanDroppedFile({
  required String rawPath,
  required bool exists,
  required bool isDirectory,
  required List<CodingWorkspaceFolder> folders,
}) {
  final absolute = p.normalize(rawPath.trim());
  if (absolute.isEmpty || !exists) {
    return CodingDroppedFilePlan(
      kind: CodingDroppedFileKind.missing,
      absolutePath: absolute,
    );
  }
  if (isDirectory) {
    return CodingDroppedFilePlan(
      kind: CodingDroppedFileKind.directory,
      absolutePath: absolute,
    );
  }
  if (codingIsPreviewImagePath(absolute)) {
    return CodingDroppedFilePlan(
      kind: CodingDroppedFileKind.image,
      absolutePath: absolute,
    );
  }
  final workspacePath = codingWorkspacePathForAbsolute(
    absolutePath: absolute,
    folders: folders,
  );
  if (workspacePath != null) {
    return CodingDroppedFilePlan(
      kind: CodingDroppedFileKind.workspace,
      absolutePath: absolute,
      workspacePath: workspacePath,
    );
  }
  return CodingDroppedFilePlan(
    kind: CodingDroppedFileKind.external,
    absolutePath: absolute.replaceAll('\\', '/'),
  );
}
