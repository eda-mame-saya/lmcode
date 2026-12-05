import 'dart:convert';

/// ワークスペース直下を見て、Swift 補完とビルドをどの経路で起動するか決める。
class CodingSwiftRootPlan {
  const CodingSwiftRootPlan._({
    required this.kind,
    this.containerName,
    this.message,
  });

  const CodingSwiftRootPlan.inactive()
      : this._(kind: CodingSwiftRootKind.inactive);

  const CodingSwiftRootPlan.package()
      : this._(kind: CodingSwiftRootKind.swiftPackage);

  const CodingSwiftRootPlan.xcode(String name)
      : this._(kind: CodingSwiftRootKind.xcodeProject, containerName: name);

  const CodingSwiftRootPlan.workspace(String name)
      : this._(kind: CodingSwiftRootKind.xcodeWorkspace, containerName: name);

  const CodingSwiftRootPlan.blocked(String message)
      : this._(kind: CodingSwiftRootKind.blocked, message: message);

  final CodingSwiftRootKind kind;

  /// ルート直下の `.xcodeproj` または `.xcworkspace` の名前。
  final String? containerName;

  final String? message;

  bool get usesXcode =>
      kind == CodingSwiftRootKind.xcodeProject ||
      kind == CodingSwiftRootKind.xcodeWorkspace;

  /// 互換。中身は [containerName]。
  String? get xcodeprojName => containerName;

  static CodingSwiftRootPlan from({
    required List<String> xcodeprojNames,
    List<String> xcworkspaceNames = const [],
    required bool hasPackageSwift,
  }) {
    final workspaces = [
      for (final name in xcworkspaceNames)
        if (name.endsWith('.xcworkspace')) name,
    ];
    if (workspaces.length > 1) {
      return const CodingSwiftRootPlan.blocked(
        'Swift補完: .xcworkspace が複数のためオフ',
      );
    }
    if (workspaces.length == 1) {
      return CodingSwiftRootPlan.workspace(workspaces.single);
    }
    if (xcodeprojNames.length > 1) {
      return const CodingSwiftRootPlan.blocked(
        'Swift補完: .xcodeproj が複数のためオフ',
      );
    }
    if (xcodeprojNames.length == 1) {
      return CodingSwiftRootPlan.xcode(xcodeprojNames.single);
    }
    if (hasPackageSwift) return const CodingSwiftRootPlan.package();
    return const CodingSwiftRootPlan.inactive();
  }
}

enum CodingSwiftRootKind {
  inactive,
  swiftPackage,
  xcodeProject,
  xcodeWorkspace,
  blocked,
}

/// スキーム名がテスト用に見える。
bool codingSwiftSchemeLooksLikeTest(String name) {
  final n = name.trim().toLowerCase();
  return n.endsWith('tests') || n.endsWith('uitest') || n.endsWith('uitests');
}

/// 覚えていたスキーム、コンテナ名、テスト以外、の順で1つ選ぶ。
///
/// 複数でもオフにしない。空なら null。
String? codingSwiftPickScheme({
  required List<String> schemes,
  String? preferred,
  String? containerName,
}) {
  final names = [
    for (final name in schemes)
      if (name.trim().isNotEmpty) name.trim(),
  ];
  if (names.isEmpty) return null;
  final pref = preferred?.trim();
  if (pref != null && pref.isNotEmpty && names.contains(pref)) return pref;
  final base = _basenameWithoutContainerExt(containerName);
  if (base != null && names.contains(base)) return base;
  final apps = [
    for (final name in names)
      if (!codingSwiftSchemeLooksLikeTest(name)) name,
  ];
  if (apps.length == 1) return apps.single;
  if (apps.isNotEmpty) return apps.first;
  return names.first;
}

String? _basenameWithoutContainerExt(String? containerName) {
  final raw = containerName?.trim() ?? '';
  if (raw.isEmpty) return null;
  final slash = raw.replaceAll('\\', '/');
  final base = slash.split('/').last;
  for (final ext in ['.xcworkspace', '.xcodeproj']) {
    if (base.endsWith(ext)) return base.substring(0, base.length - ext.length);
  }
  return base;
}

/// `contents.xcworkspacedata` からプロジェクト相対パスを取る。Pods は除く。
List<String> codingXcworkspaceProjectRefs(String xml) {
  final out = <String>[];
  final re = RegExp(r'location\s*=\s*"group:([^"]+\.xcodeproj)"');
  for (final match in re.allMatches(xml)) {
    final ref = match.group(1)?.trim().replaceAll('\\', '/');
    if (ref == null || ref.isEmpty) continue;
    if (ref.split('/').contains('Pods')) continue;
    if (out.contains(ref)) continue;
    out.add(ref);
  }
  return out;
}

/// スキーム名に合うプロジェクトを優先する。
String? codingXcworkspaceProjectRef({
  required String xml,
  String? scheme,
}) {
  final refs = codingXcworkspaceProjectRefs(xml);
  if (refs.isEmpty) return null;
  final wanted = scheme?.trim();
  if (wanted != null && wanted.isNotEmpty) {
    for (final ref in refs) {
      if (_basenameWithoutContainerExt(ref) == wanted) return ref;
    }
  }
  return refs.first;
}

/// pbxproj の SDK 記述から、索引とビルドで試す destination。
///
/// 不明なときは従来どおり macOS。iOS と macOS が両方あるときは iOS Simulator を先に試す。
List<String> codingSwiftDestinationCandidates(String? projectText) {
  const ios = [
    'generic/platform=iOS Simulator',
    'generic/platform=iOS',
  ];
  const mac = [
    'platform=macOS,arch=arm64',
    'generic/platform=macOS',
  ];
  final text = projectText ?? '';
  final hasIos = RegExp(
    r'IPHONEOS_DEPLOYMENT_TARGET|SDKROOT = iphoneos|SDKROOT = iphonesimulator',
  ).hasMatch(text);
  final hasMac = RegExp(
    r'MACOSX_DEPLOYMENT_TARGET|SDKROOT = macosx',
  ).hasMatch(text);
  if (hasIos && !hasMac) return ios;
  if (hasMac && !hasIos) return mac;
  if (hasIos && hasMac) return [...ios, ...mac];
  return mac;
}

/// destination が違うだけで失敗したログなら、次の destination を試す。
bool codingXcodeBuildDestinationRejected(String log) {
  final text = log.toLowerCase();
  return text.contains('unable to find a destination') ||
      text.contains('destination is not valid') ||
      text.contains('no matching destination') ||
      text.contains('found no available destinations') ||
      text.contains('does not support the platform');
}

/// `xcodebuild -list -json` の標準出力からスキーム名を取る。
List<String> codingSwiftSchemes(String stdout) {
  final decoded = _decodeObject(stdout);
  if (decoded == null) return const [];
  final project = decoded['project'] ?? decoded['workspace'];
  if (project is! Map) return const [];
  final schemes = project['schemes'];
  if (schemes is! List) return const [];
  return [
    for (final name in schemes)
      if ('$name'.trim().isNotEmpty) '$name'.trim(),
  ];
}

/// `xcodebuild -showBuildSettingsForIndex` からファイルごとのコンパイラ引数を取る。
Map<String, List<String>> codingSwiftCompilerArguments(String stdout) {
  final decoded = _decodeObject(stdout);
  if (decoded == null) return const {};
  final out = <String, List<String>>{};
  decoded.forEach((key, value) {
    if (value is! Map) return;
    final args = value['swiftASTCommandArguments'];
    if (args is! List) return;
    final list = <String>[
      for (final arg in args) '$arg',
    ];
    if (list.isEmpty) return;
    out[key] = list;
  });
  return out;
}

/// Swift Package の前段ビルド。
const codingSwiftPackageBuildArgs = ['build'];

/// Xcode の前段ビルド。署名はせず、コンパイルが通ることを見る。
List<String> codingXcodeBuildArgs({
  required bool workspace,
  required String containerName,
  required String scheme,
  required String destination,
}) {
  return [
    workspace ? '-workspace' : '-project',
    containerName,
    '-scheme',
    scheme,
    '-destination',
    destination,
    'CODE_SIGNING_ALLOWED=NO',
    'build',
  ];
}

/// `xcodebuild` / `swift build` のログから、エラー行と成否の行だけ残す。
///
/// [workspaceRoot] 配下の絶対パスは相対パスにする。エラー行が無いときは全文を返す。
String codingXcodeBuildLog(String raw, {String? workspaceRoot}) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final root = workspaceRoot?.trim() ?? '';
  if (root.isNotEmpty) {
    final prefix = root.endsWith('/') ? root : '$root/';
    text = text.replaceAll(prefix, '');
  }
  final lines = text.split('\n');
  final kept = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lower = line.toLowerCase();
    final interesting = lower.contains('error:') ||
        lower.contains('** build failed **') ||
        lower.contains('** build succeeded **') ||
        lower.contains('xcodebuild: error') ||
        lower.contains('error: build');
    if (!interesting) continue;
    kept.add(line.trimRight());
    for (var j = 1; j <= 2 && i + j < lines.length; j++) {
      final next = lines[i + j];
      final trimmed = next.trimLeft();
      if (next.startsWith(' ') ||
          next.startsWith('\t') ||
          trimmed.startsWith('^') ||
          trimmed.startsWith('note:')) {
        kept.add(next.trimRight());
        continue;
      }
      break;
    }
  }
  if (kept.isEmpty) return text.trim();
  return kept.join('\n');
}

Map<String, dynamic>? _decodeObject(String stdout) {
  final start = stdout.indexOf('{');
  final end = stdout.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try {
    final decoded = jsonDecode(stdout.substring(start, end + 1));
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } catch (_) {
    return null;
  }
  return null;
}
