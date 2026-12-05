/// 新規 `.swift` を Xcode ターゲットのソースへ足す。`.pbxproj` の全文を受け取り、全文を返す。
///
/// フォルダ同期（synchronized root）の配下なら書き換えない。Agent には編集させない。
enum CodingXcodeMembershipKind { added, unchanged, synchronized, unsupported }

class CodingXcodeMembershipResult {
  const CodingXcodeMembershipResult({
    required this.kind,
    required this.text,
    this.detail = '',
  });

  final CodingXcodeMembershipKind kind;
  final String text;
  final String detail;
}

CodingXcodeMembershipResult codingEnsureXcodeTargetMembership({
  required String projectText,
  required String relativePath,
  String? preferredTargetName,
}) {
  final rel = relativePath.trim().replaceAll('\\', '/');
  if (rel.isEmpty || rel.startsWith('/') || rel.contains('..')) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'パスが不正です',
    );
  }
  if (!rel.toLowerCase().endsWith('.swift')) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'Swift 以外は追加しません',
    );
  }

  final objects = _parseObjects(projectText);
  if (objects.isEmpty) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'project.pbxproj を読めません',
    );
  }
  final byId = {for (final obj in objects) obj.id: obj};
  _PbxObj? project;
  for (final obj in objects) {
    if (obj.isa == 'PBXProject') {
      project = obj;
      break;
    }
  }
  if (project == null || project.mainGroup == null) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'PBXProject がありません',
    );
  }

  final target = _pickTarget(objects, preferredTargetName);
  if (target == null) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'アプリターゲットがありません',
    );
  }

  final groupPaths = _groupPaths(project.mainGroup!, byId);
  for (final id in target.syncGroups) {
    final path = groupPaths[id] ?? byId[id]?.path?.trim();
    if (path == null || path.isEmpty) continue;
    if (rel == path || rel.startsWith('$path/')) {
      return CodingXcodeMembershipResult(
        kind: CodingXcodeMembershipKind.synchronized,
        text: projectText,
        detail: path,
      );
    }
  }

  final sources = _sourcesPhase(target, byId);
  if (sources == null) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'Sources ビルドフェーズがありません',
    );
  }

  final existing = _findFileRef(rel, groupPaths, byId);
  final used = _usedIds(projectText);
  final edits = <_Edit>[];

  if (existing != null) {
    if (_sourcesContainsFile(sources, existing, byId)) {
      return CodingXcodeMembershipResult(
        kind: CodingXcodeMembershipKind.unchanged,
        text: projectText,
      );
    }
    final buildId = _newId('build:$rel', used);
    final fileName = rel.split('/').last;
    edits.add(
      _Edit(
        _insertListItemOffset(projectText, sources, 'files'),
        _listLine(buildId, '$fileName in Sources'),
      ),
    );
    edits.add(
      _Edit(
        _sectionInsertOffset(projectText, 'PBXBuildFile'),
        _buildFileLine(buildId, existing, fileName),
      ),
    );
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.added,
      text: _applyEdits(projectText, edits),
      detail: target.name ?? target.id,
    );
  }

  final dir = rel.contains('/') ? rel.substring(0, rel.lastIndexOf('/')) : '';
  final fileName = rel.split('/').last;
  final parent = _deepestGroup(dir, project.mainGroup!, groupPaths);
  if (parent == null) {
    return CodingXcodeMembershipResult(
      kind: CodingXcodeMembershipKind.unsupported,
      text: projectText,
      detail: 'グループを特定できません',
    );
  }

  final fileId = _newId('file:$rel', used);
  final remainder = _remainder(dir, parent.path);
  if (remainder.isEmpty) {
    edits.add(
      _Edit(
        _insertListItemOffset(projectText, byId[parent.id]!, 'children'),
        _listLine(fileId, fileName),
      ),
    );
  } else {
    final groupIds = [
      for (var i = 0; i < remainder.length; i++)
        _newId('group:${parent.path}/$i/${remainder[i]}', used),
    ];
    edits.add(
      _Edit(
        _insertListItemOffset(projectText, byId[parent.id]!, 'children'),
        _listLine(groupIds.first, remainder.first),
      ),
    );
    for (var i = 0; i < remainder.length; i++) {
      final isLast = i == remainder.length - 1;
      final childId = isLast ? fileId : groupIds[i + 1];
      final childComment = isLast ? fileName : remainder[i + 1];
      edits.add(
        _Edit(
          _sectionInsertOffset(projectText, 'PBXGroup'),
          _groupBlock(
            groupIds[i],
            remainder[i],
            childId: childId,
            childComment: childComment,
          ),
        ),
      );
    }
  }

  edits.add(
    _Edit(
      _sectionInsertOffset(projectText, 'PBXFileReference'),
      _fileRefLine(fileId, fileName),
    ),
  );
  final buildId = _newId('build:$rel', used);
  edits.add(
    _Edit(
      _sectionInsertOffset(projectText, 'PBXBuildFile'),
      _buildFileLine(buildId, fileId, fileName),
    ),
  );
  edits.add(
    _Edit(
      _insertListItemOffset(projectText, sources, 'files'),
      _listLine(buildId, '$fileName in Sources'),
    ),
  );

  return CodingXcodeMembershipResult(
    kind: CodingXcodeMembershipKind.added,
    text: _applyEdits(projectText, edits),
    detail: target.name ?? target.id,
  );
}

class _ParentGroup {
  const _ParentGroup(this.id, this.path);
  final String id;
  final String path;
}

class _Edit {
  _Edit(this.offset, this.text);
  final int offset;
  String text;
}

class _PbxObj {
  _PbxObj(this.id, this.bodyStart, this.bodyEnd, this.body);
  final String id;
  final int bodyStart;
  final int bodyEnd;
  final String body;
  String isa = '';
  String? path;
  String? name;
  String? sourceTree;
  String? productType;
  String? mainGroup;
  String? fileRef;
  List<String> children = const [];
  List<String> buildPhases = const [];
  List<String> files = const [];
  List<String> syncGroups = const [];
}

List<_PbxObj> _parseObjects(String text) {
  final marker = text.indexOf('objects = {');
  if (marker < 0) return const [];
  final open = text.indexOf('{', marker);
  if (open < 0) return const [];
  final out = <_PbxObj>[];
  var i = open + 1;
  while (i < text.length) {
    while (i < text.length && _isSpace(text[i])) {
      i++;
    }
    if (i >= text.length) break;
    if (text.startsWith('};', i)) break;
    if (text.startsWith('/*', i)) {
      final end = text.indexOf('*/', i + 2);
      if (end < 0) break;
      i = end + 2;
      continue;
    }
    final idMatch = RegExp(r'([A-Fa-f0-9]{24})\b').matchAsPrefix(text, i);
    if (idMatch == null) {
      i++;
      continue;
    }
    final id = idMatch.group(1)!;
    final brace = text.indexOf('{', idMatch.end);
    if (brace < 0) break;
    final close = _matchBrace(text, brace);
    if (close < 0) break;
    final body = text.substring(brace + 1, close);
    final obj = _PbxObj(id, brace + 1, close, body);
    obj.isa = _attr(body, 'isa') ?? '';
    obj.path = _attr(body, 'path');
    obj.name = _attr(body, 'name');
    obj.sourceTree = _attr(body, 'sourceTree');
    obj.productType = _attr(body, 'productType');
    obj.mainGroup = _idAttr(body, 'mainGroup');
    obj.fileRef = _idAttr(body, 'fileRef');
    obj.children = _idList(body, 'children');
    obj.buildPhases = _idList(body, 'buildPhases');
    obj.files = _idList(body, 'files');
    obj.syncGroups = _idList(body, 'fileSystemSynchronizedGroups');
    out.add(obj);
    i = close + 1;
  }
  return out;
}

bool _isSpace(String ch) => ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r';

int _matchBrace(String text, int open) {
  var depth = 0;
  var i = open;
  while (i < text.length) {
    if (text.startsWith('/*', i)) {
      final end = text.indexOf('*/', i + 2);
      if (end < 0) return -1;
      i = end + 2;
      continue;
    }
    final ch = text[i];
    if (ch == '"') {
      i++;
      while (i < text.length) {
        if (text[i] == '\\' && i + 1 < text.length) {
          i += 2;
          continue;
        }
        if (text[i] == '"') break;
        i++;
      }
      i++;
      continue;
    }
    if (ch == '{') depth++;
    if (ch == '}') {
      depth--;
      if (depth == 0) return i;
    }
    i++;
  }
  return -1;
}

String? _attr(String body, String key) {
  final match = RegExp(
    '$key = ("([^"]*)"|([^;]+));',
  ).firstMatch(body);
  if (match == null) return null;
  final quoted = match.group(2);
  if (quoted != null) return quoted;
  return match.group(3)?.trim();
}

String? _idAttr(String body, String key) {
  final match = RegExp('$key = ([A-Fa-f0-9]{24})\\b').firstMatch(body);
  return match?.group(1);
}

List<String> _idList(String body, String key) {
  final match = RegExp('$key = \\(([^)]*)\\);', dotAll: true).firstMatch(body);
  if (match == null) return const [];
  return [
    for (final id in RegExp(r'[A-Fa-f0-9]{24}').allMatches(match.group(1)!))
      id.group(0)!,
  ];
}

_PbxObj? _pickTarget(List<_PbxObj> objects, String? preferred) {
  final apps = [
    for (final obj in objects)
      if (obj.isa == 'PBXNativeTarget' &&
          obj.productType == 'com.apple.product-type.application')
        obj,
  ];
  final wanted = preferred?.trim();
  if (wanted != null && wanted.isNotEmpty) {
    for (final app in apps) {
      if (app.name == wanted) return app;
    }
  }
  if (apps.length == 1) return apps.single;
  if (apps.isNotEmpty) return apps.first;
  return null;
}

Map<String, String> _groupPaths(String mainGroup, Map<String, _PbxObj> byId) {
  final out = <String, String>{};
  void walk(String id, String parentPath) {
    final obj = byId[id];
    if (obj == null) return;
    if (obj.isa != 'PBXGroup' &&
        obj.isa != 'PBXFileSystemSynchronizedRootGroup') {
      return;
    }
    final comp = obj.path?.trim() ?? '';
    final full = comp.isEmpty
        ? parentPath
        : (parentPath.isEmpty ? comp : '$parentPath/$comp');
    out[id] = full;
    for (final child in obj.children) {
      walk(child, full);
    }
  }

  walk(mainGroup, '');
  return out;
}

_PbxObj? _sourcesPhase(_PbxObj target, Map<String, _PbxObj> byId) {
  for (final id in target.buildPhases) {
    final phase = byId[id];
    if (phase != null && phase.isa == 'PBXSourcesBuildPhase') return phase;
  }
  return null;
}

String? _findFileRef(
  String rel,
  Map<String, String> groupPaths,
  Map<String, _PbxObj> byId,
) {
  for (final entry in groupPaths.entries) {
    final group = byId[entry.key];
    if (group == null || group.isa != 'PBXGroup') continue;
    for (final child in group.children) {
      final ref = byId[child];
      if (ref == null || ref.isa != 'PBXFileReference') continue;
      final resolved = _resolvedRefPath(entry.value, ref);
      if (resolved == rel) return ref.id;
    }
  }
  return null;
}

String _resolvedRefPath(String groupPath, _PbxObj ref) {
  final path = ref.path?.trim() ?? '';
  if (path.isEmpty) return groupPath;
  if (ref.sourceTree == 'SOURCE_ROOT') return path;
  if (groupPath.isEmpty) return path;
  return '$groupPath/$path';
}

bool _sourcesContainsFile(
  _PbxObj sources,
  String fileRefId,
  Map<String, _PbxObj> byId,
) {
  for (final id in sources.files) {
    final build = byId[id];
    if (build != null && build.fileRef == fileRefId) return true;
  }
  return false;
}

_ParentGroup? _deepestGroup(
  String dir,
  String mainGroup,
  Map<String, String> groupPaths,
) {
  String? bestId;
  var bestPath = '';
  var bestLen = -1;
  for (final entry in groupPaths.entries) {
    final path = entry.value;
    final matches = dir == path ||
        (path.isNotEmpty && dir.startsWith('$path/')) ||
        (path.isEmpty && entry.key == mainGroup);
    if (!matches) continue;
    if (path.length >= bestLen) {
      bestLen = path.length;
      bestId = entry.key;
      bestPath = path;
    }
  }
  if (bestId == null) return null;
  return _ParentGroup(bestId, bestPath);
}

List<String> _remainder(String dir, String parentPath) {
  if (dir.isEmpty || dir == parentPath) return const [];
  final rest = parentPath.isEmpty ? dir : dir.substring(parentPath.length + 1);
  if (rest.isEmpty) return const [];
  return rest.split('/');
}

Set<String> _usedIds(String text) => {
  for (final match in RegExp(r'[A-Fa-f0-9]{24}').allMatches(text))
    match.group(0)!.toUpperCase(),
};

String _newId(String seed, Set<String> used) {
  var h1 = 0x811c9dc5;
  var h2 = 0x01000193;
  var h3 = 0x811c9dc5 ^ seed.length;
  for (final c in seed.codeUnits) {
    h1 = (h1 ^ c) * 0x01000193;
    h2 = (h2 ^ (c + 3)) * 0x01000193;
    h3 = (h3 ^ (c * 13)) * 0x01000193;
  }
  String hex(int h) => (h & 0x7fffffff).toRadixString(16).padLeft(8, '0');
  var n = 0;
  while (true) {
    final id = (hex(h1 + n) + hex(h2 + n * 17) + hex(h3 + n * 31))
        .substring(0, 24)
        .toUpperCase();
    if (used.add(id)) return id;
    n++;
  }
}

int _insertListItemOffset(String text, _PbxObj obj, String key) {
  final region = text.substring(obj.bodyStart, obj.bodyEnd);
  final marker = '$key = (';
  final at = region.indexOf(marker);
  if (at < 0) {
    throw StateError('$key がありません');
  }
  final close = region.indexOf(');', at);
  if (close < 0) throw StateError('$key が閉じていません');
  return obj.bodyStart + close;
}

int _sectionInsertOffset(String text, String section) {
  final end = text.indexOf('/* End $section section */');
  if (end >= 0) return end;
  final begin = text.indexOf('/* Begin $section section */');
  if (begin >= 0) {
    final nl = text.indexOf('\n', begin);
    return nl < 0 ? begin : nl + 1;
  }
  final root = text.lastIndexOf('rootObject =');
  return root < 0 ? text.length : root;
}

String _listLine(String id, String comment) => '\t\t\t\t$id /* $comment */,\n';

String _fileRefLine(String id, String fileName) =>
    '\t\t$id /* $fileName */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${_pbxToken(fileName)}; sourceTree = "<group>"; };\n';

String _buildFileLine(String id, String fileRef, String fileName) =>
    '\t\t$id /* $fileName in Sources */ = {isa = PBXBuildFile; fileRef = $fileRef /* $fileName */; };\n';

String _groupBlock(
  String id,
  String segment, {
  required String childId,
  required String childComment,
}) {
  final child = '\t\t\t\t$childId /* $childComment */,\n';
  return '''
\t\t$id /* $segment */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
$child\t\t\t);
\t\t\tpath = ${_pbxToken(segment)};
\t\t\tsourceTree = "<group>";
\t\t};
''';
}

String _pbxToken(String value) {
  if (RegExp(r'''[\s"']''').hasMatch(value)) {
    return '"${value.replaceAll('\\', '\\\\').replaceAll('"', '\\"')}"';
  }
  return value;
}

String _applyEdits(String text, List<_Edit> edits) {
  final ordered = [...edits]..sort((a, b) => b.offset.compareTo(a.offset));
  var out = text;
  for (final edit in ordered) {
    out = out.replaceRange(edit.offset, edit.offset, edit.text);
  }
  return out;
}
