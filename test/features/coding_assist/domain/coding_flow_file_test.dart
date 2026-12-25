import 'dart:convert';
import 'dart:io';

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_map.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_flow_file.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_scan.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_search.dart';
import 'package:lmcode/features/coding_assist/domain/entities/coding_assist_entities.dart';
import 'package:lmcode/features/coding_assist/presentation/widget/flow/coding_flow_editor_pane.dart';
import 'package:lmcode/features/coding_assist/presentation/widget/flow/coding_flow_session_store.dart';
import 'package:lmcode/theme.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CodingFlowFile パス判定・拡張子補完', () {
    test('isFlowPath は大小問わず .lmflow だけを true にする', () {
      expect(CodingFlowFile.isFlowPath('a.lmflow'), isTrue);
      expect(CodingFlowFile.isFlowPath('docs/Main.LMFLOW'), isTrue);
      expect(CodingFlowFile.isFlowPath(r'sub\chart.lmflow'), isTrue);
      expect(CodingFlowFile.isFlowPath('a.json'), isFalse);
      expect(CodingFlowFile.isFlowPath('a.lmflow.bak'), isFalse);
      expect(CodingFlowFile.isFlowPath(''), isFalse);
      expect(CodingFlowFile.isFlowPath(null), isFalse);
    });

    test('ensureExtension は .lmflow を重複させず補う', () {
      expect(CodingFlowFile.ensureExtension('login_flow'), 'login_flow.lmflow');
      expect(
        CodingFlowFile.ensureExtension('docs/login_flow.lmflow'),
        'docs/login_flow.lmflow',
      );
      expect(
        CodingFlowFile.ensureExtension('docs/login_flow.LMFLOW'),
        'docs/login_flow.lmflow',
      );
      expect(CodingFlowFile.ensureExtension('   '), '');
      expect(CodingFlowFile.ensureExtension('docs/'), '');
      expect(CodingFlowFile.ensureExtension('.lmflow'), '');
      expect(CodingFlowFile.ensureExtension('docs/.lmflow'), '');
    });
  });

  group('CodingFlowFile 読み書き・接続検証', () {
    test('空文字および emptyContent は正常な空フロー図として読める', () {
      final c1 = CodingFlowFile.createController();
      expect(CodingFlowFile.loadIntoController('', c1).isOk, isTrue);
      expect(c1.components, isEmpty);
      expect(c1.links, isEmpty);
      c1.dispose();

      final empty = CodingFlowFile.emptyContent();
      final decoded = jsonDecode(empty) as Map<String, dynamic>;
      expect(decoded['format'], 'lmcode-flow');
      expect(decoded['version'], 1);
      expect(decoded['diagram'], isA<Map<String, dynamic>>());

      final c2 = CodingFlowFile.createController();
      expect(CodingFlowFile.loadIntoController(empty, c2).isOk, isTrue);
      expect(c2.components, isEmpty);
      c2.dispose();
    });

    test('図形 5 種と線（ラベルあり／なし）が .lmflow で往復できる', () {
      final src = CodingFlowFile.createController();
      final ids = <CodingFlowShapeKind, String>{};
      var idx = 0;
      for (final kind in CodingFlowShapeKind.values) {
        final id = 'n_${kind.id}';
        ids[kind] = id;
        src.addComponent(
          ComponentData<CodingFlowNodeData>(
            id: id,
            type: kind.id,
            position: Offset(40.0 * idx, 80.0 * idx),
            size: kind.defaultSize,
            minSize: CodingFlowShapeKind.minSize,
            ports: CodingFlowShapeKind.defaultPorts,
            data: CodingFlowNodeData(shape: kind, text: '${kind.label}テスト\n2行目'),
          ),
        );
        idx++;
      }

      final yesLinkId = src.connect(
        sourceComponentId: ids[CodingFlowShapeKind.decision]!,
        targetComponentId: ids[CodingFlowShapeKind.process]!,
        sourcePort: 'right',
        targetPort: 'left',
        routing: LinkRouting.orthogonal,
        linkStyle: CodingFlowFile.defaultLinkStyle,
        data: const CodingFlowLinkData(label: 'Yes'),
      );
      final plainLinkId = src.connect(
        sourceComponentId: ids[CodingFlowShapeKind.process]!,
        targetComponentId: ids[CodingFlowShapeKind.terminal]!,
        sourcePort: 'bottom',
        targetPort: 'top',
        routing: LinkRouting.orthogonal,
        linkStyle: CodingFlowFile.defaultLinkStyle,
      );
      expect(yesLinkId, isNotEmpty);
      expect(plainLinkId, isNotEmpty);

      // 自己接続は拒否される
      expect(
        src.canConnect(
          sourceComponentId: ids[CodingFlowShapeKind.process]!,
          targetComponentId: ids[CodingFlowShapeKind.process]!,
          sourcePort: 'right',
          targetPort: 'left',
        ),
        isFalse,
      );
      expect(
        () => src.connect(
          sourceComponentId: ids[CodingFlowShapeKind.process]!,
          targetComponentId: ids[CodingFlowShapeKind.process]!,
          sourcePort: 'right',
          targetPort: 'left',
        ),
        throwsArgumentError,
      );

      final encoded = CodingFlowFile.encode(src);
      src.dispose();

      final dst = CodingFlowFile.createController();
      final res = CodingFlowFile.loadIntoController(encoded, dst);
      expect(res.isOk, isTrue);
      expect(dst.components.length, CodingFlowShapeKind.values.length);
      expect(dst.links.length, 2);

      for (final kind in CodingFlowShapeKind.values) {
        final comp = dst.getComponent('n_${kind.id}');
        expect(comp.data?.shape, kind);
        expect(comp.data?.text, '${kind.label}テスト\n2行目');
      }

      final labels = dst.links.values.map((l) => l.data?.label ?? '').toSet();
      expect(labels, {'Yes', ''});
      dst.dispose();
    });

    test('壊れた JSON・別 format・未知 version・data 欠落はエラーになり既存図を壊さない', () {
      final controller = CodingFlowFile.createController();
      controller.addComponent(
        ComponentData<CodingFlowNodeData>(
          id: 'keep_me',
          type: 'process',
          position: const Offset(10, 20),
          size: CodingFlowShapeKind.process.defaultSize,
          data: const CodingFlowNodeData(
            shape: CodingFlowShapeKind.process,
            text: '保持される図形',
          ),
        ),
      );

      final badSamples = <String>[
        '{not json',
        '[]',
        jsonEncode({'format': 'other', 'version': 1, 'diagram': {}}),
        jsonEncode({'format': 'lmcode-flow', 'version': 99, 'diagram': {}}),
        jsonEncode({'format': 'lmcode-flow', 'version': 1, 'diagram': 'bad'}),
        jsonEncode({
          'format': 'lmcode-flow',
          'version': 1,
          'diagram': {
            'components': [
              {
                'id': 'c1',
                'position': [0.0, 0.0],
                'size': [120.0, 60.0],
                'min_size': [60.0, 32.0],
              },
            ],
            'links': [],
          },
        }),
        jsonEncode({
          'format': 'lmcode-flow',
          'version': 1,
          'diagram': {
            'components': [
              {
                'id': 'c1',
                'position': [0.0, 0.0],
                'size': [120.0, 60.0],
                'min_size': [60.0, 32.0],
                'dynamic_data': {'shape': 'unknown_shape', 'text': 'x'},
              },
            ],
            'links': [],
          },
        }),
      ];

      for (final sample in badSamples) {
        final result = CodingFlowFile.loadIntoController(sample, controller);
        expect(result.isOk, isFalse, reason: 'sample should fail: $sample');
        expect(controller.componentExists('keep_me'), isTrue);
        expect(controller.components.length, 1);
      }

      controller.dispose();
    });
  });

  group('CodingFlowSessionStore 履歴管理', () {
    test('タブ切替・単一 RENAME で Undo 履歴を維持し、reloadEpoch 更新でリセットする', () {
      final store = CodingFlowSessionStore();
      final initialContent = CodingFlowFile.emptyContent();
      const tabA = CodingOpenTab(
        relativePath: 'flows/a.lmflow',
        content: '',
        flowDiagram: true,
      );

      final session = store.sessionFor(tabA);
      session.editing.transaction(() {
        session.controller.addComponent(
          ComponentData<CodingFlowNodeData>(
            id: 'node_1',
            type: 'process',
            position: const Offset(20, 30),
            size: CodingFlowShapeKind.process.defaultSize,
            data: const CodingFlowNodeData(
              shape: CodingFlowShapeKind.process,
              text: '処理1',
            ),
          ),
        );
      });
      expect(session.editing.canUndo, isTrue);

      // RENAME: flows/a.lmflow -> flows/renamed.lmflow
      final editedContent = CodingFlowFile.encode(session.controller);
      final renamedTab = CodingOpenTab(
        relativePath: 'flows/renamed.lmflow',
        content: editedContent,
        dirty: true,
        flowDiagram: true,
      );
      store.syncOpenTabs([renamedTab]);
      expect(store.peek('flows/a.lmflow'), isNull);
      final afterRename = store.sessionFor(renamedTab);
      expect(identical(afterRename, session), isTrue);
      expect(afterRename.editing.canUndo, isTrue);

      // ディスクから再読込（reloadEpoch 増加）で Undo 履歴がリセットされる
      final reloadedTab = renamedTab.copyWith(
        content: initialContent,
        dirty: false,
        reloadEpoch: 1,
      );
      store.syncOpenTabs([reloadedTab]);
      expect(afterRename.controller.components, isEmpty);
      expect(afterRename.editing.canUndo, isFalse);

      // タブを閉じると破棄される
      store.syncOpenTabs(const []);
      expect(store.peek('flows/renamed.lmflow'), isNull);
      store.dispose();
    });
  });

  group('Agent・検索・実装マップからの .lmflow 除外', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lmcode_flow_test_');
      await File(p.join(tempDir.path, 'main.dart')).writeAsString(
        'void main() {\n  print("SECRET_KEYWORD");\n}\n',
      );
      await File(p.join(tempDir.path, 'chart.lmflow')).writeAsString(
        jsonEncode({
          'format': 'lmcode-flow',
          'version': 1,
          'diagram': {
            'components': [
              {
                'id': 'c1',
                'position': [0.0, 0.0],
                'size': [160.0, 64.0],
                'min_size': [60.0, 32.0],
                'dynamic_data': {
                  'shape': 'process',
                  'text': 'SECRET_KEYWORD in flow',
                },
              },
            ],
            'links': [],
          },
        }),
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('CodingWorkspaceScan はツリー用 unreadable に残し Agent 索引・treeText から外す',
        () async {
      final index = await CodingWorkspaceScan.scan(tempDir.path);
      expect(index.relativeFiles, contains('main.dart'));
      expect(index.relativeFiles, isNot(contains('chart.lmflow')));
      expect(index.relativeUnreadableFiles, contains('chart.lmflow'));
      expect(index.treeText, contains('main.dart'));
      expect(index.treeText, isNot(contains('chart.lmflow')));
    });

    test('CodingAgentTools の listDir / readFile / grep は .lmflow を扱わない',
        () async {
      final index = await CodingWorkspaceScan.scan(tempDir.path);
      final tools = CodingAgentTools(
        tempDir.path,
        indexedFiles: index.relativeFiles,
        indexedDirectories: index.relativeDirectories,
      );

      final listed = await tools.listDir('');
      expect(listed, contains('main.dart'));
      expect(listed, isNot(contains('chart.lmflow')));

      final readRes = await tools.readFile('chart.lmflow');
      expect(readRes, CodingFlowFile.agentUnsupportedMessage);

      final grepRes = await tools.grep(pattern: 'SECRET_KEYWORD');
      expect(grepRes, contains('main.dart'));
      expect(grepRes, isNot(contains('chart.lmflow')));
    });

    test('ワークスペース全文検索と実装マップに .lmflow が混ざらない', () async {
      final hits = await CodingWorkspaceSearch.search(
        rootPath: tempDir.path,
        query: 'SECRET_KEYWORD',
      );
      expect(hits.map((h) => h.relativePath), ['main.dart']);

      final index = await CodingWorkspaceScan.scan(tempDir.path);
      final built = CodingAgentMapBuilder.build(index);
      expect(built.indexMarkdown, isNot(contains('chart.lmflow')));
      for (final mod in built.modules) {
        expect(mod.files, isNot(contains('chart.lmflow')));
      }
    });
  });

  group('CodingFlowEditorPane ウィジェット動作', () {
    Widget wrapPane({
      required CodingFlowTabSession session,
      required ValueChanged<String> onContentChanged,
      VoidCallback? onSaveRequested,
    }) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SizedBox(
            width: 900,
            height: 600,
            child: CodingFlowEditorPane(
              session: session,
              fontSize: 13,
              onContentChanged: onContentChanged,
              onSaveRequested: onSaveRequested ?? () {},
            ),
          ),
        ),
      );
    }

    testWidgets('ツールバーから図形追加・元に戻す・やり直し・削除が動く', (tester) async {
      final session = CodingFlowTabSession.fromContent(
        content: CodingFlowFile.emptyContent(),
        reloadEpoch: 0,
      );
      addTearDown(session.dispose);

      String? latestEncoded;
      await tester.pumpWidget(
        wrapPane(
          session: session,
          onContentChanged: (next) => latestEncoded = next,
        ),
      );
      await tester.pumpAndSettle();

      // 初期状態は空
      expect(session.controller.components, isEmpty);

      // 「処理」ボタンで図形追加
      await tester.tap(find.text('処理'));
      await tester.pump();
      expect(session.controller.components.length, 1);
      expect(latestEncoded, isNotNull);

      // 元に戻す
      await tester.tap(find.byTooltip('元に戻す（⌘Z / Ctrl+Z）'));
      await tester.pump();
      expect(session.controller.components, isEmpty);

      // やり直し
      await tester.tap(find.byTooltip('やり直し（⌘⇧Z / Ctrl+⇧Z / Ctrl+Y）'));
      await tester.pump();
      expect(session.controller.components.length, 1);

      // 追加直後は選択状態なので削除できる
      session.editing.select(session.controller.components.keys.single);
      await tester.pump();
      await tester.tap(find.byTooltip('選択を削除（Delete）'));
      await tester.pump();
      expect(session.controller.components, isEmpty);
    });

    testWidgets('破損した .lmflow のときはエラー表示になり編集ツールバーを出さない', (tester) async {
      final session = CodingFlowTabSession.fromContent(
        content: '{broken json',
        reloadEpoch: 0,
      );
      addTearDown(session.dispose);

      await tester.pumpWidget(
        wrapPane(
          session: session,
          onContentChanged: (_) {},
        ),
      );
      await tester.pump();

      expect(find.text('フロー図を読み込めません'), findsOneWidget);
      expect(find.byTooltip('元に戻す（⌘Z / Ctrl+Z）'), findsNothing);
    });
  });
}
