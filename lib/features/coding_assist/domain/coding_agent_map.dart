import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'coding_text_file.dart';
import 'coding_workspace_kind.dart';
import 'coding_workspace_scan.dart';

/// 実装マップ（AGENTS.md / `.agent/map/`）の相対パス定数。
abstract final class CodingAgentMapPaths {
  static const agentsMd = 'AGENTS.md';
  static const agentDir = '.agent';
  static const mapDir = '.agent/map';
  static const indexMd = '.agent/map/INDEX.md';
  static const manifestJson = '.agent/map/manifest.json';
  static const modulesDir = '.agent/map/modules';
  static const notesMd = '.agent/notes.md';

  static const beginMarker = '<!-- lmcode:agent-map:begin -->';
  static const endMarker = '<!-- lmcode:agent-map:end -->';

  static const manifestVersion = 1;
  static const maxModules = 12;
  static const maxFilesPerModule = 24;
  static const defaultSnippetChars = 4000;
  static const enrichMaxFiles = 6;
  static const enrichCharsPerFile = 1600;
  static const enrichTotalChars = 9000;

  static String moduleRelativePath(String id) => '$modulesDir/$id.md';
}

/// 生成モード（UI 選択）。
enum CodingAgentMapGenerateMode {
  /// 索引からの決定的骨格のみ。
  skeleton,

  /// 骨格のあと module ごとに LLM で責務・フロー等を埋める。
  withLlm,
}

/// 1 モジュール分の生成結果。
final class CodingAgentMapModule {
  const CodingAgentMapModule({
    required this.id,
    required this.title,
    required this.roots,
    required this.files,
    required this.dependsOn,
    required this.contentHash,
    required this.markdown,
    this.indexSummary,
  });

  final String id;
  final String title;
  final List<String> roots;
  final List<String> files;
  final List<String> dependsOn;
  final String contentHash;
  final String markdown;

  /// INDEX 表の「何をするか」。LLM 埋め後に入る。
  final String? indexSummary;

  Map<String, Object?> toManifestJson() => {
        'id': id,
        'title': title,
        'roots': roots,
        'files_sample': files.take(12).toList(),
        'depends_on': dependsOn,
        'content_hash': contentHash,
        if (indexSummary != null && indexSummary!.trim().isNotEmpty)
          'index_summary': indexSummary,
      };

  CodingAgentMapModule copyWith({
    String? markdown,
    String? indexSummary,
  }) {
    return CodingAgentMapModule(
      id: id,
      title: title,
      roots: roots,
      files: files,
      dependsOn: dependsOn,
      contentHash: contentHash,
      markdown: markdown ?? this.markdown,
      indexSummary: indexSummary ?? this.indexSummary,
    );
  }
}

/// メモリ上の実装マップ一式。
final class CodingAgentMapBuilt {
  const CodingAgentMapBuilt({
    required this.wsKind,
    required this.rootLabel,
    required this.modules,
    required this.indexMarkdown,
    required this.agentsAutoBlock,
    required this.manifestJson,
    this.llmEnriched = false,
  });

  final CodingWorkspaceKind wsKind;
  final String rootLabel;
  final List<CodingAgentMapModule> modules;
  final String indexMarkdown;
  final String agentsAutoBlock;
  final String manifestJson;
  final bool llmEnriched;

  /// modules を差し替えて INDEX／AGENTS／manifest を再合成する。
  CodingAgentMapBuilt withModules(
    List<CodingAgentMapModule> modules, {
    required bool llmEnriched,
  }) {
    return CodingAgentMapBuilder.fromModules(
      wsKind: wsKind,
      rootLabel: rootLabel,
      modules: modules,
      llmEnriched: llmEnriched,
    );
  }
}

/// 索引から実装マップを決定的に組み立てる。
abstract final class CodingAgentMapBuilder {
  static CodingAgentMapBuilt build(CodingWorkspaceIndex index) {
    final files = [
      for (final f in index.relativeFiles) f.replaceAll('\\', '/'),
    ];
    final dirs = [
      for (final d in index.relativeDirectories) d.replaceAll('\\', '/'),
    ];
    final modules = _modulesFor(index.kind, files, dirs);
    return fromModules(
      wsKind: index.kind,
      rootLabel: index.rootLabel,
      modules: modules,
      llmEnriched: false,
    );
  }

  static CodingAgentMapBuilt fromModules({
    required CodingWorkspaceKind wsKind,
    required String rootLabel,
    required List<CodingAgentMapModule> modules,
    required bool llmEnriched,
  }) {
    final indexMd = _buildIndexMarkdown(
      kind: wsKind,
      rootLabel: rootLabel,
      modules: modules,
    );
    final agentsBlock = _buildAgentsAutoBlock(
      kind: wsKind,
      rootLabel: rootLabel,
      modules: modules,
    );
    final manifest = <String, Object?>{
      'version': CodingAgentMapPaths.manifestVersion,
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'ws_kind': wsKind.name,
      'root_label': rootLabel,
      'llm_enriched': llmEnriched,
      'modules': [for (final m in modules) m.toManifestJson()],
    };
    return CodingAgentMapBuilt(
      wsKind: wsKind,
      rootLabel: rootLabel,
      modules: modules,
      indexMarkdown: indexMd,
      agentsAutoBlock: agentsBlock,
      manifestJson: const JsonEncoder.withIndent('  ').convert(manifest),
      llmEnriched: llmEnriched,
    );
  }

  static List<CodingAgentMapModule> _modulesFor(
    CodingWorkspaceKind kind,
    List<String> files,
    List<String> dirs,
  ) {
    final specs = kind == CodingWorkspaceKind.flutter
        ? _flutterModuleSpecs(files, dirs)
        : _genericModuleSpecs(files, dirs);

    // 最長ルート優先でファイルを1 module にだけ割り当てる。
    final assigned = <String, String>{}; // file -> module id
    final sortedSpecs = [...specs]..sort((a, b) {
        final al = a.roots.map(_rootLength).fold<int>(0, (m, e) => e > m ? e : m);
        final bl = b.roots.map(_rootLength).fold<int>(0, (m, e) => e > m ? e : m);
        return bl.compareTo(al);
      });
    for (final file in files) {
      for (final spec in sortedSpecs) {
        if (spec.roots.any((r) => _underRoot(file, r))) {
          assigned[file] = spec.id;
          break;
        }
      }
    }

    final modules = <CodingAgentMapModule>[];
    for (final spec in specs) {
      final moduleFiles = [
        for (final e in assigned.entries)
          if (e.value == spec.id) e.key,
      ]..sort();
      final sample =
          moduleFiles.take(CodingAgentMapPaths.maxFilesPerModule).toList();
      const depends = <String>[];
      final hash = _hashOf(sample);
      modules.add(
        CodingAgentMapModule(
          id: spec.id,
          title: spec.title,
          roots: spec.roots,
          files: sample,
          dependsOn: depends,
          contentHash: hash,
          markdown: moduleMarkdown(
            id: spec.id,
            title: spec.title,
            roots: spec.roots,
            files: sample,
            dependsOn: depends,
          ),
        ),
      );
    }
    return modules;
  }

  static int _rootLength(String root) {
    final r = root.replaceAll('\\', '/');
    if (r.isEmpty || r == '.') return 0;
    return r.split('/').where((e) => e.isNotEmpty).length;
  }

  static List<_ModuleSpec> _flutterModuleSpecs(
    List<String> files,
    List<String> dirs,
  ) {
    final specs = <_ModuleSpec>[
      const _ModuleSpec(
        id: 'app_root',
        title: 'app root',
        roots: ['.', 'lib'],
      ),
    ];

    final hasCore = dirs.any((d) => d == 'lib/core' || d.startsWith('lib/core/')) ||
        files.any((f) => f.startsWith('lib/core/'));
    if (hasCore) {
      specs.add(
        const _ModuleSpec(id: 'core', title: 'core', roots: ['lib/core']),
      );
    }

    final featureIds = dirs
        .where((d) => d.startsWith('lib/features/') && d.split('/').length == 3)
        .map((d) => d.split('/')[2])
        .where((id) => id.isNotEmpty && !_isAgentDir(id))
        .toSet()
        .toList()
      ..sort();

    for (final id in featureIds) {
      if (specs.length >= CodingAgentMapPaths.maxModules) break;
      specs.add(
        _ModuleSpec(
          id: _safeId(id),
          title: id,
          roots: ['lib/features/$id'],
        ),
      );
    }

    // Deduplicate by id, cap.
    final seen = <String>{};
    final out = <_ModuleSpec>[];
    for (final s in specs) {
      if (!seen.add(s.id)) continue;
      out.add(s);
      if (out.length >= CodingAgentMapPaths.maxModules) break;
    }
    return out;
  }

  static List<_ModuleSpec> _genericModuleSpecs(
    List<String> files,
    List<String> dirs,
  ) {
    final topDirs = dirs
        .where((d) => !d.contains('/'))
        .where((d) => !_isAgentDir(d))
        .where((d) => !CodingWorkspaceScan.isExcludedDirName(d))
        .toList();

    int priority(String name) {
      if (CodingWorkspaceScan.highPriorityDirNames.contains(name)) return 0;
      return 1;
    }

    topDirs.sort((a, b) {
      final p = priority(a).compareTo(priority(b));
      if (p != 0) return p;
      return a.compareTo(b);
    });

    final specs = <_ModuleSpec>[];
    for (final name in topDirs) {
      if (specs.length >= CodingAgentMapPaths.maxModules) break;
      // Prefer expanding one level under src/lib/app/Sources when many children.
      final children = dirs
          .where((d) => d.startsWith('$name/') && d.split('/').length == 2)
          .map((d) => d.split('/')[1])
          .where((c) => !_isAgentDir(c) && !CodingWorkspaceScan.isExcludedDirName(c))
          .toList()
        ..sort();
      if (children.length >= 2 &&
          (name == 'lib' ||
              name == 'src' ||
              name == 'app' ||
              name == 'Sources' ||
              name == 'features')) {
        for (final child in children) {
          if (specs.length >= CodingAgentMapPaths.maxModules) break;
          specs.add(
            _ModuleSpec(
              id: _safeId(child),
              title: '$name/$child',
              roots: ['$name/$child'],
            ),
          );
        }
      } else {
        specs.add(
          _ModuleSpec(
            id: _safeId(name),
            title: name,
            roots: [name],
          ),
        );
      }
    }

    if (specs.length > CodingAgentMapPaths.maxModules) {
      final head = specs.take(CodingAgentMapPaths.maxModules - 1).toList();
      final restRoots = [
        for (final s in specs.skip(CodingAgentMapPaths.maxModules - 1))
          ...s.roots,
      ];
      head.add(
        _ModuleSpec(id: 'other', title: 'other', roots: restRoots),
      );
      return head;
    }
    if (specs.isEmpty) {
      final rootFiles = files.where((f) => !f.contains('/')).take(12).toList();
      if (rootFiles.isNotEmpty) {
        return [
          const _ModuleSpec(id: 'workspace', title: 'workspace', roots: ['.']),
        ];
      }
      return [
        const _ModuleSpec(id: 'workspace', title: 'workspace', roots: ['.']),
      ];
    }
    return specs;
  }

  static bool _underRoot(String filePath, String root) {
    final r = root.replaceAll('\\', '/');
    if (r.isEmpty || r == '.') {
      return !filePath.contains('/');
    }
    return filePath == r || filePath.startsWith('$r/');
  }

  static bool _isAgentDir(String name) {
    return name == '.agent' ||
        name == '.agents' ||
        name == '.lmcode' ||
        name == '.cursor' ||
        name == '.continue' ||
        name == '.claude' ||
        name == '.codex' ||
        name == '.git';
  }

  static String _safeId(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    if (cleaned.isEmpty) return 'module';
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }

  static String _hashOf(List<String> files) {
    // 簡易: パス連結の hashCode（決定的・短命でよい）。
    return files.join('|').hashCode.toRadixString(16);
  }

  static String _buildIndexMarkdown({
    required CodingWorkspaceKind kind,
    required String rootLabel,
    required List<CodingAgentMapModule> modules,
  }) {
    final buf = StringBuffer()
      ..writeln('# Agent Map')
      ..writeln()
      ..writeln(
        '- WS: ${CodingWorkspaceKindDetect.displayLabel(kind)} / root: `$rootLabel`',
      )
      ..writeln('- 詳細は `.agent/map/modules/`。必要な id だけ読む。全文一括読込は禁止。')
      ..writeln()
      ..writeln('## 領域')
      ..writeln()
      ..writeln('| id | 何をするか | 見る場所 |')
      ..writeln('|----|------------|----------|');
    for (final m in modules) {
      final roots = m.roots.map((r) => r == '.' ? '(root)' : r).join(', ');
      final what = (m.indexSummary?.trim().isNotEmpty == true)
          ? m.indexSummary!.trim()
          : m.title;
      buf.writeln('| `${m.id}` | $what | `$roots` |');
    }
    buf
      ..writeln()
      ..writeln('## 依頼の振り分け')
      ..writeln()
      ..writeln('- まずこの INDEX で領域を決める')
      ..writeln('- 次に `.agent/map/modules/{id}.md` を `retrieve_local` または read する')
      ..writeln('- 人手メモは `.agent/notes.md`')
      ..writeln();
    var text = buf.toString();
    if (text.length > 8000) {
      text = '${text.substring(0, 8000)}\n…\n';
    }
    return text;
  }

  static String _buildAgentsAutoBlock({
    required CodingWorkspaceKind kind,
    required String rootLabel,
    required List<CodingAgentMapModule> modules,
  }) {
    final buf = StringBuffer()
      ..writeln('## Implementation map (auto)')
      ..writeln()
      ..writeln(
        'WS: **${CodingWorkspaceKindDetect.displayLabel(kind)}** (`$rootLabel`).',
      )
      ..writeln(
        '詳細は `.agent/map/INDEX.md`。領域ごとに `.agent/map/modules/` を読む。'
        '全文を一度に読まないこと。',
      )
      ..writeln()
      ..writeln('| id | roots |')
      ..writeln('|----|-------|');
    for (final m in modules) {
      final roots = m.roots.map((r) => r == '.' ? '(root)' : r).join(', ');
      buf.writeln('| `${m.id}` | `$roots` |');
    }
    buf.writeln();
    return buf.toString().trimRight();
  }

  static String moduleMarkdown({
    required String id,
    required String title,
    required List<String> roots,
    required List<String> files,
    required List<String> dependsOn,
    String responsibility = '（未記入。実装を読んで補完すること）',
    String flows = '1. （未記入）',
    String cautions = '- パスは索引にあるものだけを使う',
  }) {
    final buf = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln('id: `$id`')
      ..writeln()
      ..writeln('## 責務')
      ..writeln()
      ..writeln(responsibility.trim())
      ..writeln()
      ..writeln('## 主要ファイル')
      ..writeln();
    if (files.isEmpty) {
      buf.writeln('- （索引上のファイルなし）');
    } else {
      for (final f in files) {
        buf.writeln('- `$f`');
      }
    }
    buf
      ..writeln()
      ..writeln('## ルート')
      ..writeln();
    for (final r in roots) {
      buf.writeln('- `${r == '.' ? '(workspace root)' : r}`');
    }
    buf
      ..writeln()
      ..writeln('## 依存')
      ..writeln();
    if (dependsOn.isEmpty) {
      buf.writeln('- （自動推定なし）');
    } else {
      for (final d in dependsOn) {
        buf.writeln('- `$d`');
      }
    }
    buf
      ..writeln()
      ..writeln('## 典型フロー')
      ..writeln()
      ..writeln(flows.trim())
      ..writeln()
      ..writeln('## 変更時の注意')
      ..writeln()
      ..writeln(cautions.trim())
      ..writeln();
    return buf.toString();
  }
}

final class _ModuleSpec {
  const _ModuleSpec({
    required this.id,
    required this.title,
    required this.roots,
  });

  final String id;
  final String title;
  final List<String> roots;
}

/// ディスクへの書き込み。
abstract final class CodingAgentMapWriter {
  static Future<void> write(String workspaceRoot, CodingAgentMapBuilt built) async {
    final root = workspaceRoot.trim();
    if (root.isEmpty) {
      throw StateError('workspaceRoot is empty');
    }

    final mapDir = Directory(p.join(root, CodingAgentMapPaths.mapDir));
    await mapDir.create(recursive: true);
    final modulesDir = Directory(p.join(root, CodingAgentMapPaths.modulesDir));
    await modulesDir.create(recursive: true);

    // notes.md は無ければ作る。既存は触らない。
    final notes = File(p.join(root, CodingAgentMapPaths.notesMd));
    if (!await notes.exists()) {
      await notes.parent.create(recursive: true);
      await notes.writeAsString(
        '# Agent notes\n\n（人手メモ。実装マップ再生成では上書きされない）\n',
        flush: true,
      );
    }

    await File(p.join(root, CodingAgentMapPaths.indexMd)).writeAsString(
      built.indexMarkdown,
      flush: true,
    );
    await File(p.join(root, CodingAgentMapPaths.manifestJson)).writeAsString(
      '${built.manifestJson}\n',
      flush: true,
    );

    // 古い modules を消してから書き直す（削除された id を残さない）。
    if (await modulesDir.exists()) {
      await for (final entity in modulesDir.list()) {
        if (entity is File && entity.path.endsWith('.md')) {
          await entity.delete();
        }
      }
    }
    for (final m in built.modules) {
      final path = p.join(root, CodingAgentMapPaths.moduleRelativePath(m.id));
      await File(path).writeAsString(m.markdown, flush: true);
    }

    final agentsFile = File(p.join(root, CodingAgentMapPaths.agentsMd));
    final nextAgents = mergeAgentsMarkdown(
      existing: await agentsFile.exists()
          ? await CodingTextFile.read(agentsFile)
          : null,
      autoBlock: built.agentsAutoBlock,
      kind: built.wsKind,
      rootLabel: built.rootLabel,
    );
    await agentsFile.writeAsString(nextAgents, flush: true);
  }

  /// `AGENTS.md` の自動ブロックを差し替え、マーカー外は保持する。
  static String mergeAgentsMarkdown({
    required String? existing,
    required String autoBlock,
    required CodingWorkspaceKind kind,
    required String rootLabel,
  }) {
    final block = '${CodingAgentMapPaths.beginMarker}\n'
        '$autoBlock\n'
        '${CodingAgentMapPaths.endMarker}\n';
    final raw = existing?.replaceAll('\r\n', '\n') ?? '';
    if (raw.trim().isEmpty) {
      return _defaultAgentsShell(kind: kind, rootLabel: rootLabel, block: block);
    }
    final begin = raw.indexOf(CodingAgentMapPaths.beginMarker);
    final end = raw.indexOf(CodingAgentMapPaths.endMarker);
    if (begin >= 0 && end > begin) {
      final before = raw.substring(0, begin);
      final after = raw.substring(end + CodingAgentMapPaths.endMarker.length);
      final trimmedAfter = after.startsWith('\n') ? after.substring(1) : after;
      return '$before$block$trimmedAfter';
    }
    final base = raw.endsWith('\n') ? raw : '$raw\n';
    return '$base\n$block';
  }

  static String _defaultAgentsShell({
    required CodingWorkspaceKind kind,
    required String rootLabel,
    required String block,
  }) {
    final label = CodingWorkspaceKindDetect.displayLabel(kind);
    return '# AGENTS.md\n'
        '\n'
        'このリポジトリ（`$rootLabel`）の Agent 向け入口。'
        '種別: **$label**。\n'
        '\n'
        '## 読み方\n'
        '\n'
        '- 短い入口はこのファイル\n'
        '- 実装の鳥瞰は `.agent/map/INDEX.md`\n'
        '- 領域詳細は `.agent/map/modules/`\n'
        '- 人手メモは `.agent/notes.md`\n'
        '\n'
        '$block';
  }
}

/// system 注入用の読み取り。
abstract final class CodingAgentMapReader {
  static Future<String?> readIndexSnippet(
    String workspaceRoot, {
    int maxChars = CodingAgentMapPaths.defaultSnippetChars,
  }) async {
    final root = workspaceRoot.trim();
    if (root.isEmpty) return null;

    final indexFile = File(p.join(root, CodingAgentMapPaths.indexMd));
    if (await indexFile.exists()) {
      return _clip(await CodingTextFile.read(indexFile), maxChars);
    }

    final agents = File(p.join(root, CodingAgentMapPaths.agentsMd));
    if (!await agents.exists()) return null;
    final text = await CodingTextFile.read(agents);
    final extracted = extractAutoBlock(text);
    if (extracted == null || extracted.trim().isEmpty) return null;
    return _clip(extracted, maxChars);
  }

  /// system 組み立て用（同期）。ディスク I/O 失敗時は null。
  static String? readIndexSnippetSync(
    String workspaceRoot, {
    int maxChars = CodingAgentMapPaths.defaultSnippetChars,
  }) {
    final root = workspaceRoot.trim();
    if (root.isEmpty) return null;
    try {
      final indexFile = File(p.join(root, CodingAgentMapPaths.indexMd));
      if (indexFile.existsSync()) {
        return _clip(CodingTextFile.readSync(indexFile), maxChars);
      }
      final agents = File(p.join(root, CodingAgentMapPaths.agentsMd));
      if (!agents.existsSync()) return null;
      final extracted = extractAutoBlock(CodingTextFile.readSync(agents));
      if (extracted == null || extracted.trim().isEmpty) return null;
      return _clip(extracted, maxChars);
    } catch (_) {
      return null;
    }
  }

  static String? extractAutoBlock(String agentsMarkdown) {
    final raw = agentsMarkdown.replaceAll('\r\n', '\n');
    final begin = raw.indexOf(CodingAgentMapPaths.beginMarker);
    final end = raw.indexOf(CodingAgentMapPaths.endMarker);
    if (begin < 0 || end <= begin) return null;
    return raw
        .substring(begin + CodingAgentMapPaths.beginMarker.length, end)
        .trim();
  }

  static Future<bool> exists(String workspaceRoot) async {
    final root = workspaceRoot.trim();
    if (root.isEmpty) return false;
    final index = File(p.join(root, CodingAgentMapPaths.indexMd));
    if (await index.exists()) return true;
    return File(p.join(root, CodingAgentMapPaths.agentsMd)).exists();
  }

  static String _clip(String text, int maxChars) {
    final t = text.trimRight();
    if (t.length <= maxChars) return t;
    return '${t.substring(0, maxChars)}\n…';
  }
}

/// LLM が返す module 埋め込み結果。
final class CodingAgentMapEnrichment {
  const CodingAgentMapEnrichment({
    required this.responsibility,
    required this.flows,
    required this.cautions,
    required this.indexSummary,
  });

  final String responsibility;
  final String flows;
  final String cautions;
  final String indexSummary;
}

/// module 単位の LLM 埋め（プロンプト・パース・適用）。
abstract final class CodingAgentMapEnricher {
  static const systemPrompt =
      'あなたはコードベースの実装マップ編集者です。'
      '指定形式の Markdown 見出しだけを出力する。'
      '前置き・挨拶・結び・コードフェンス・思考タグは禁止。'
      '推測パスを書かない。与えられたパスと抜粋だけを根拠にする。';

  static String userPrompt({
    required CodingWorkspaceKind kind,
    required CodingAgentMapModule module,
    required String fileExcerpts,
  }) {
    final roots = module.roots.map((r) => r == '.' ? '(root)' : r).join(', ');
    final files = module.files.isEmpty
        ? '（なし）'
        : module.files.map((f) => '- $f').join('\n');
    return '''
ワークスペース種別: ${CodingWorkspaceKindDetect.displayLabel(kind)}
module id: ${module.id}
title: ${module.title}
roots: $roots

主要ファイル:
$files

抜粋（根拠）:
$fileExcerpts

次の見出しだけをこの順で出力せよ。各見出しの直後に本文。
## 責務
（3〜5行。この領域が何をするか）
## 典型フロー
（番号リスト。1〜5項目）
## 変更時の注意
（箇条書き。2〜5項目）
## 要約
（INDEX用。1行・40字以内。何をするか）
''';
  }

  static CodingAgentMapEnrichment? parseReply(String reply) {
    final text = reply.replaceAll('\r\n', '\n').trim();
    if (text.isEmpty) return null;
    final responsibility = _section(text, '責務');
    final flows = _section(text, '典型フロー');
    final cautions = _section(text, '変更時の注意');
    final summary = _section(text, '要約');
    if (responsibility == null &&
        flows == null &&
        cautions == null &&
        summary == null) {
      return null;
    }
    return CodingAgentMapEnrichment(
      responsibility: (responsibility ?? '（未記入）').trim(),
      flows: (flows ?? '1. （未記入）').trim(),
      cautions: (cautions ?? '- パスは索引にあるものだけを使う').trim(),
      indexSummary: _oneLine(summary ?? ''),
    );
  }

  static CodingAgentMapModule apply(
    CodingAgentMapModule module,
    CodingAgentMapEnrichment enrichment,
  ) {
    final markdown = CodingAgentMapBuilder.moduleMarkdown(
      id: module.id,
      title: module.title,
      roots: module.roots,
      files: module.files,
      dependsOn: module.dependsOn,
      responsibility: enrichment.responsibility,
      flows: enrichment.flows,
      cautions: enrichment.cautions,
    );
    final summary = enrichment.indexSummary.trim().isEmpty
        ? module.title
        : enrichment.indexSummary.trim();
    return module.copyWith(markdown: markdown, indexSummary: summary);
  }

  /// 根拠抜粋を読む。失敗ファイルは飛ばす。
  static Future<String> loadExcerpts(
    String workspaceRoot,
    List<String> relativeFiles, {
    int maxFiles = CodingAgentMapPaths.enrichMaxFiles,
    int maxCharsPerFile = CodingAgentMapPaths.enrichCharsPerFile,
    int maxTotal = CodingAgentMapPaths.enrichTotalChars,
  }) async {
    final buf = StringBuffer();
    var used = 0;
    var count = 0;
    for (final rel in relativeFiles) {
      if (count >= maxFiles || used >= maxTotal) break;
      final file = File(p.join(workspaceRoot, rel));
      if (!await file.exists()) continue;
      try {
        var body = await CodingTextFile.read(file);
        if (body.trim().isEmpty) continue;
        if (body.length > maxCharsPerFile) {
          body = '${body.substring(0, maxCharsPerFile)}\n…';
        }
        final chunk = '### $rel\n$body\n\n';
        if (used + chunk.length > maxTotal && used > 0) break;
        buf.write(chunk);
        used += chunk.length;
        count++;
      } catch (_) {
        // 読めないファイルは無視
      }
    }
    if (buf.isEmpty) return '（抜粋なし。パス一覧だけを根拠にする）';
    return buf.toString().trimRight();
  }

  static String? _section(String text, String heading) {
    final pattern = RegExp(
      '^##\\s*$heading\\s*\$',
      multiLine: true,
    );
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    final start = match.end;
    final next = RegExp(r'^##\s+', multiLine: true).firstMatch(text.substring(start));
    final end = next == null ? text.length : start + next.start;
    return text.substring(start, end).trim();
  }

  static String _oneLine(String raw) {
    final line = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll('|', '/')
        .trim();
    if (line.isEmpty) return '';
    return line.length <= 40 ? line : '${line.substring(0, 40)}…';
  }
}
