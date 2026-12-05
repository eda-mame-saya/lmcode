import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/coding_swift_launch.dart';
import '../domain/coding_xcode_membership.dart';
import 'coding_xcode_selection_store.dart';
import 'swift_build_server.dart';

/// 新規 `.swift` を、開いている Xcode プロジェクトのターゲットへ足す。
///
/// 足したときだけ短い文言を返す。同期フォルダや Swift Package は null。
/// 失敗してもファイル作成自体は成功させて、理由の文言を返す。
Future<String?> codingEnsureSwiftTargetMembership({
  required String workspaceRoot,
  required String relativePath,
  CodingXcodeSelectionStore? store,
}) async {
  try {
    final plan = inspectSwiftWorkspaceRoot(workspaceRoot);
    if (plan.kind == CodingSwiftRootKind.swiftPackage ||
        plan.kind == CodingSwiftRootKind.inactive) {
      return null;
    }
    if (plan.kind == CodingSwiftRootKind.blocked) {
      return plan.message;
    }
    final scheme = await (store ?? CodingXcodeSelectionStore()).readScheme(
      workspaceRoot,
    );
    final projectRel = await _projectRelative(
      workspaceRoot: workspaceRoot,
      plan: plan,
      scheme: scheme,
    );
    if (projectRel == null) {
      return 'ターゲットに追加できませんでした: プロジェクトが見つかりません';
    }
    final pathInProject = _pathInsideProject(projectRel, relativePath);
    if (pathInProject == null) {
      return 'ターゲットに追加できませんでした: ファイルがプロジェクトの外です';
    }
    final pbx = File(
      p.join(workspaceRoot, projectRel, 'project.pbxproj'),
    );
    if (!await pbx.exists()) {
      return 'ターゲットに追加できませんでした: project.pbxproj がありません';
    }
    final original = await pbx.readAsString();
    final result = codingEnsureXcodeTargetMembership(
      projectText: original,
      relativePath: pathInProject,
      preferredTargetName: scheme,
    );
    switch (result.kind) {
      case CodingXcodeMembershipKind.added:
        if (result.text != original) {
          await pbx.writeAsString(result.text);
        }
        return 'ターゲットに追加: $relativePath';
      case CodingXcodeMembershipKind.synchronized:
      case CodingXcodeMembershipKind.unchanged:
        return null;
      case CodingXcodeMembershipKind.unsupported:
        final detail = result.detail.trim();
        return detail.isEmpty
            ? 'ターゲットに追加できませんでした'
            : 'ターゲットに追加できませんでした: $detail';
    }
  } catch (e) {
    return 'ターゲットに追加できませんでした: $e';
  }
}

Future<String?> _projectRelative({
  required String workspaceRoot,
  required CodingSwiftRootPlan plan,
  required String? scheme,
}) async {
  final name = plan.containerName;
  if (name == null || name.isEmpty) return null;
  if (plan.kind == CodingSwiftRootKind.xcodeProject) return name;
  final data = File(p.join(workspaceRoot, name, 'contents.xcworkspacedata'));
  if (!await data.exists()) return null;
  final xml = await data.readAsString();
  return codingXcworkspaceProjectRef(xml: xml, scheme: scheme);
}

/// pbxproj 内のパスは、`.xcodeproj` があるディレクトリ基準。
String? _pathInsideProject(String projectRel, String relativePath) {
  final rel = relativePath.trim().replaceAll('\\', '/');
  final projectDir = p
      .dirname(projectRel)
      .replaceAll('\\', '/');
  if (projectDir.isEmpty || projectDir == '.') return rel;
  if (rel == projectDir) return '';
  final prefix = '$projectDir/';
  if (!rel.startsWith(prefix)) return null;
  return rel.substring(prefix.length);
}
