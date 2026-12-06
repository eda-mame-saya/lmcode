import 'package:equatable/equatable.dart';
import 'package:path/path.dart' as p;

import 'coding_workspace_kind.dart';
import 'coding_workspace_scan.dart';

/// 開いているプロジェクトフォルダ 1 件。
final class CodingWorkspaceFolder extends Equatable {
  const CodingWorkspaceFolder({
    required this.rootPath,
    required this.label,
    required this.index,
    this.gitBranch,
  });

  final String rootPath;

  /// ワークスペース内で一意な表示名。複数フォルダのときパスの接頭辞になる。
  final String label;
  final CodingWorkspaceIndex index;
  final String? gitBranch;

  CodingWorkspaceKind get kind => index.kind;

  CodingWorkspaceFolder copyWith({
    String? label,
    CodingWorkspaceIndex? index,
    String? gitBranch,
    bool clearGitBranch = false,
  }) {
    return CodingWorkspaceFolder(
      rootPath: rootPath,
      label: label ?? this.label,
      index: index ?? this.index,
      gitBranch: clearGitBranch ? null : (gitBranch ?? this.gitBranch),
    );
  }

  @override
  List<Object?> get props => [
    rootPath,
    label,
    kind,
    gitBranch,
    index.relativeFiles.length,
  ];
}

/// ワークスペースパスを、どのフォルダのどの相対パスかに分けた結果。
final class CodingWorkspaceLocation {
  const CodingWorkspaceLocation({
    required this.folder,
    required this.innerRelative,
  });

  final CodingWorkspaceFolder folder;

  /// そのフォルダの中の相対パス。フォルダ直下は空。
  final String innerRelative;

  String get rootPath => folder.rootPath;

  String get absolute => p.normalize(p.join(rootPath, innerRelative));
}

/// 最近開いたワークスペース。`roots` の先頭がアンカー。
final class CodingRecentWorkspace extends Equatable {
  const CodingRecentWorkspace({required this.roots, this.lastOpenedAt});

  final List<String> roots;
  final DateTime? lastOpenedAt;

  String get anchor => roots.isEmpty ? '' : roots.first;

  /// 同じ順序・同じパスだけを同一とみなす。
  String get id => roots.map(CodingWorkspaceSession.compareKey).join('\n');

  String get title {
    if (roots.length <= 1) {
      return roots.isEmpty ? '' : p.basename(roots.first);
    }
    return '${p.basename(roots.first)} + ${roots.length - 1}';
  }

  String get subtitle => roots.join('  ·  ');

  bool matches(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed == id) return true;
    if (roots.length == 1 &&
        CodingWorkspaceSession.compareKey(roots.single) ==
            CodingWorkspaceSession.compareKey(trimmed)) {
      return true;
    }
    return false;
  }

  @override
  List<Object?> get props => [id];
}

/// 複数フォルダのパス規則と追加可否（基本設計 17）。
abstract final class CodingWorkspaceSession {
  static const maxFolders = 8;

  static String compareKey(String path) =>
      p.normalize(path.trim()).replaceAll('\\', '/');

  static String labelFor(String rootPath, Set<String> used) {
    final normalized = compareKey(rootPath);
    final base = p.basename(normalized);
    if (base.isNotEmpty && !used.contains(base)) return base;
    final parent = p.basename(p.dirname(normalized));
    final withParent = parent.isEmpty || parent == base || parent == '.'
        ? base
        : '$parent/$base';
    if (withParent.isNotEmpty && !used.contains(withParent)) return withParent;
    final stem = base.isEmpty ? 'folder' : base;
    var n = 2;
    while (used.contains('$stem ($n)')) {
      n++;
    }
    return '$stem ($n)';
  }

  static List<CodingWorkspaceFolder> assignLabels(
    List<CodingWorkspaceFolder> folders,
  ) {
    final used = <String>{};
    final out = <CodingWorkspaceFolder>[];
    for (final folder in folders) {
      final label = labelFor(folder.rootPath, used);
      used.add(label);
      out.add(folder.copyWith(label: label));
    }
    return out;
  }

  /// 追加できない理由。追加できるときは null。
  static String? rejection({
    required List<CodingWorkspaceFolder> existing,
    required String candidate,
  }) {
    final path = candidate.trim();
    if (path.isEmpty) return 'フォルダを選べません';
    if (existing.length >= maxFolders) {
      return 'フォルダは$maxFolders件までです';
    }
    final key = compareKey(path);
    for (final folder in existing) {
      final have = compareKey(folder.rootPath);
      if (have == key) return 'すでに開いています';
      if (have.startsWith('$key/') || key.startsWith('$have/')) {
        return 'このフォルダは、開いているフォルダの中か、それを含むため追加できません';
      }
    }
    return null;
  }

  static bool _unsafe(String inner) {
    if (inner.isEmpty) return false;
    if (inner.startsWith('/') || p.isAbsolute(inner)) return true;
    return inner.split('/').any((segment) => segment == '..');
  }

  static CodingWorkspaceLocation? locate({
    required List<CodingWorkspaceFolder> folders,
    required String workspacePath,
  }) {
    if (folders.isEmpty) return null;
    var path = workspacePath.replaceAll('\\', '/').trim();
    while (path.startsWith('./')) {
      path = path.substring(2);
    }
    if (path == '.' || path == '/') path = '';
    if (path.endsWith('/') && path.isNotEmpty) {
      path = path.substring(0, path.length - 1);
    }
    if (_unsafe(path)) return null;
    if (folders.length == 1) {
      return CodingWorkspaceLocation(
        folder: folders.first,
        innerRelative: path,
      );
    }
    final ordered = [...folders]
      ..sort((a, b) => b.label.length.compareTo(a.label.length));
    for (final folder in ordered) {
      final label = folder.label;
      if (label.isEmpty) continue;
      if (path == label) {
        return CodingWorkspaceLocation(folder: folder, innerRelative: '');
      }
      final prefix = '$label/';
      if (path.startsWith(prefix)) {
        final inner = path.substring(prefix.length);
        if (_unsafe(inner)) return null;
        return CodingWorkspaceLocation(folder: folder, innerRelative: inner);
      }
    }
    return null;
  }

  static String qualify(
    List<CodingWorkspaceFolder> folders,
    CodingWorkspaceFolder folder,
    String innerRelative,
  ) {
    var inner = innerRelative.replaceAll('\\', '/').trim();
    if (inner == '.' || inner == '/') inner = '';
    if (folders.length <= 1) return inner;
    if (inner.isEmpty) return folder.label;
    return '${folder.label}/$inner';
  }

  /// フォルダ内の相対パスに表示名を足す。
  ///
  /// 先頭が同じでも、すでに接頭辞が付いているとはみなさない。
  /// Xcode のようにフォルダ名と同じディレクトリが中にあると、
  /// `MyApp/ContentView.swift` はフォルダ内パスであり、
  /// 複数フォルダでは `MyApp/MyApp/ContentView.swift` にする。
  static String addPrefix(String label, String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    if (label.isEmpty) return normalized;
    if (normalized.isEmpty) return label;
    return '$label/$normalized';
  }

  static String removePrefix(String label, String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    if (label.isEmpty) return normalized;
    if (normalized == label) return '';
    final prefix = '$label/';
    if (normalized.startsWith(prefix)) {
      return normalized.substring(prefix.length);
    }
    return normalized;
  }

  /// パスを所有する表示名。`work` と `work/app` のように片方が他方の
  /// 接頭辞になるときは、長い方を選ぶ。
  static String? owningLabel(Iterable<String> labels, String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return null;
    String? best;
    for (final raw in labels) {
      final label = raw.replaceAll('\\', '/').trim();
      if (label.isEmpty) continue;
      final hit = normalized == label || normalized.startsWith('$label/');
      if (!hit) continue;
      if (best == null || label.length > best.length) best = label;
    }
    return best;
  }

  /// 表示名が一致するフォルダ。無ければアンカー（先頭）を第一候補にする。
  static CodingWorkspaceLocation? resolveLocation({
    required List<CodingWorkspaceFolder> folders,
    required String workspacePath,
  }) {
    if (folders.isEmpty) return null;
    final direct = locate(folders: folders, workspacePath: workspacePath);
    if (direct != null) return direct;
    if (folders.length <= 1) return null;
    return locate(folders: [folders.first], workspacePath: workspacePath);
  }

  /// 複数フォルダのパスを `表示名/...` に揃える。単一のときは接頭辞を付けない。
  static String canonicalize({
    required List<CodingWorkspaceFolder> folders,
    required String raw,
  }) {
    final normalized = normalizeInput(raw, folders: folders);
    if (folders.length <= 1) return normalized;
    final located = resolveLocation(
      folders: folders,
      workspacePath: normalized,
    );
    if (located == null) return normalized;
    return qualify(folders, located.folder, located.innerRelative);
  }

  /// 複数フォルダのとき、フォルダ名の接頭辞は落とさない。
  static String normalizeInput(
    String raw, {
    required List<CodingWorkspaceFolder> folders,
  }) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    s = s.replaceAll('`', '').replaceAll('"', '').replaceAll("'", '');
    s = s.replaceAll('\\', '/');
    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    if (s.endsWith('/') && s.length > 1) {
      s = s.substring(0, s.length - 1);
    }
    if (p.isAbsolute(s)) {
      final abs = p.normalize(s).replaceAll('\\', '/');
      final ordered = [...folders]
        ..sort(
          (a, b) => compareKey(
            b.rootPath,
          ).length.compareTo(compareKey(a.rootPath).length),
        );
      for (final folder in ordered) {
        final root = compareKey(folder.rootPath);
        if (abs == root) return qualify(folders, folder, '');
        if (abs.startsWith('$root/')) {
          return qualify(folders, folder, abs.substring(root.length + 1));
        }
      }
    }
    final normalized = p.normalize(s).replaceAll('\\', '/');
    if (normalized == '.' || normalized == './') return '';
    return normalized;
  }

  static String? absolutePath({
    required List<CodingWorkspaceFolder> folders,
    required String? fallbackRoot,
    required String workspacePath,
  }) {
    if (folders.isNotEmpty) {
      final located = locate(folders: folders, workspacePath: workspacePath);
      if (located == null) return null;
      return located.absolute;
    }
    final root = fallbackRoot?.trim() ?? '';
    if (root.isEmpty) return null;
    final relative = workspacePath.replaceAll('\\', '/').trim();
    if (_unsafe(relative)) return null;
    return p.normalize(p.join(root, relative));
  }
}
