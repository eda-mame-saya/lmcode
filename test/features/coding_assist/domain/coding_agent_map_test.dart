import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_map.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_scan.dart';
import 'package:path/path.dart' as p;

void main() {
  CodingWorkspaceIndex flutterIndex() {
    return const CodingWorkspaceIndex(
      rootPath: '/tmp/demo_app',
      rootLabel: 'demo_app',
      relativeFiles: [
        'pubspec.yaml',
        'README.md',
        'lib/main.dart',
        'lib/core/theme.dart',
        'lib/features/coding_assist/coding_assist_page.dart',
        'lib/features/coding_assist/bloc.dart',
        'lib/features/api_settings/settings_page.dart',
        'lib/features/drive/drive.dart',
      ],
      relativeDirectories: [
        'lib',
        'lib/core',
        'lib/features',
        'lib/features/coding_assist',
        'lib/features/api_settings',
        'lib/features/drive',
      ],
      treeText: 'demo_app/\n  lib/\n',
      truncated: false,
      kind: CodingWorkspaceKind.flutter,
    );
  }

  test('Flutter 索引から feature modules を立てる', () {
    final built = CodingAgentMapBuilder.build(flutterIndex());
    final ids = built.modules.map((m) => m.id).toList();
    expect(ids, contains('app_root'));
    expect(ids, contains('core'));
    expect(ids, contains('coding_assist'));
    expect(ids, contains('api_settings'));
    expect(ids, contains('drive'));

    final coding = built.modules.firstWhere((m) => m.id == 'coding_assist');
    expect(
      coding.files,
      contains('lib/features/coding_assist/coding_assist_page.dart'),
    );
    expect(coding.files.every((f) => f.startsWith('lib/features/coding_assist/')), isTrue);

    final appRoot = built.modules.firstWhere((m) => m.id == 'app_root');
    expect(appRoot.files, contains('pubspec.yaml'));
    expect(appRoot.files, contains('lib/main.dart'));
    expect(
      appRoot.files.any((f) => f.startsWith('lib/features/')),
      isFalse,
    );

    expect(built.indexMarkdown, contains('coding_assist'));
    expect(built.agentsAutoBlock, contains('.agent/map/INDEX.md'));
    expect(built.manifestJson, contains('"ws_kind": "flutter"'));
  });

  test('出力パスは索引内のみ', () {
    final built = CodingAgentMapBuilder.build(flutterIndex());
    final indexed = flutterIndex().relativeFiles.toSet();
    for (final m in built.modules) {
      for (final f in m.files) {
        expect(indexed.contains(f), isTrue, reason: f);
      }
    }
  });

  test('AGENTS.md マーカー外と notes.md を再生成で保持する', () async {
    final dir = await Directory.systemTemp.createTemp('lmcode_agent_map_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final built1 = CodingAgentMapBuilder.build(flutterIndex());
    await CodingAgentMapWriter.write(dir.path, built1);

    final agentsPath = p.join(dir.path, CodingAgentMapPaths.agentsMd);
    final notesPath = p.join(dir.path, CodingAgentMapPaths.notesMd);
    await File(agentsPath).writeAsString(
      '# AGENTS.md\n\n人手の注意書き\n\n'
      '${CodingAgentMapPaths.beginMarker}\n'
      'old auto\n'
      '${CodingAgentMapPaths.endMarker}\n',
    );
    await File(notesPath).writeAsString('# keep me\n');

    final built2 = CodingAgentMapBuilder.build(flutterIndex());
    await CodingAgentMapWriter.write(dir.path, built2);

    final agents = await File(agentsPath).readAsString();
    expect(agents, contains('人手の注意書き'));
    expect(agents, contains(CodingAgentMapPaths.beginMarker));
    expect(agents, contains('Implementation map (auto)'));
    expect(agents, isNot(contains('old auto')));

    final notes = await File(notesPath).readAsString();
    expect(notes, '# keep me\n');

    expect(await File(p.join(dir.path, CodingAgentMapPaths.indexMd)).exists(), isTrue);
    expect(
      await File(
        p.join(
          dir.path,
          CodingAgentMapPaths.moduleRelativePath('coding_assist'),
        ),
      ).exists(),
      isTrue,
    );

    final snippet = await CodingAgentMapReader.readIndexSnippet(dir.path);
    expect(snippet, isNotNull);
    expect(snippet!, contains('Agent Map'));
  });

  test('mergeAgentsMarkdown はマーカー無しでも追記する', () {
    final merged = CodingAgentMapWriter.mergeAgentsMarkdown(
      existing: '# AGENTS.md\n\nhand\n',
      autoBlock: '## Implementation map (auto)\n\nx\n',
      kind: CodingWorkspaceKind.flutter,
      rootLabel: 'demo',
    );
    expect(merged, contains('hand'));
    expect(merged, contains(CodingAgentMapPaths.beginMarker));
    expect(merged, contains('Implementation map (auto)'));
  });

  test('LLM 応答をパースして module と INDEX 要約に適用する', () {
    const reply = '''
## 責務
コーディングアシスト画面と Agent を担う。

## 典型フロー
1. WS を開く
2. Agent に依頼する

## 変更時の注意
- Bloc と画面仕様を揃える

## 要約
S16 コーディングアシスト本体
''';
    final parsed = CodingAgentMapEnricher.parseReply(reply);
    expect(parsed, isNotNull);
    expect(parsed!.responsibility, contains('コーディングアシスト'));
    expect(parsed.flows, contains('WS を開く'));
    expect(parsed.indexSummary, 'S16 コーディングアシスト本体');

    final built = CodingAgentMapBuilder.build(flutterIndex());
    final raw = built.modules.firstWhere((m) => m.id == 'coding_assist');
    final enriched = CodingAgentMapEnricher.apply(raw, parsed);
    expect(enriched.markdown, contains('コーディングアシスト画面'));
    expect(enriched.markdown, contains('lib/features/coding_assist/'));
    expect(enriched.indexSummary, 'S16 コーディングアシスト本体');

    final rebuilt = built.withModules(
      [
        for (final m in built.modules)
          if (m.id == 'coding_assist') enriched else m,
      ],
      llmEnriched: true,
    );
    expect(rebuilt.llmEnriched, isTrue);
    expect(rebuilt.indexMarkdown, contains('S16 コーディングアシスト本体'));
    expect(rebuilt.manifestJson, contains('"llm_enriched": true'));
  });

  test('見出しが無い LLM 応答は null', () {
    expect(CodingAgentMapEnricher.parseReply('ただの雑談'), isNull);
  });
}
