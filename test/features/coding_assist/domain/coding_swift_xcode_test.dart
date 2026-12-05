import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/data/coding_xcode_membership_io.dart';
import 'package:lmcode/features/coding_assist/data/coding_xcode_selection_store.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_flow.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_progress.dart';
import 'package:lmcode/features/coding_assist/domain/coding_flutter_verify_policy.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';
import 'package:lmcode/features/coding_assist/domain/coding_swift_launch.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/domain/coding_xcode_membership.dart';
import 'package:path/path.dart' as p;

void main() {
  group('スキームと destination', () {
    test('xcworkspace が1つあれば xcodeproj より優先する', () {
      final plan = CodingSwiftRootPlan.from(
        xcodeprojNames: const ['App.xcodeproj'],
        xcworkspaceNames: const ['App.xcworkspace'],
        hasPackageSwift: true,
      );
      expect(plan.kind, CodingSwiftRootKind.xcodeWorkspace);
      expect(plan.containerName, 'App.xcworkspace');
    });

    test('覚えたスキームを使い、無ければテスト以外を選ぶ', () {
      expect(
        codingSwiftPickScheme(
          schemes: const ['App', 'AppTests', 'AppUITests'],
          preferred: 'AppTests',
          containerName: 'App.xcodeproj',
        ),
        'AppTests',
      );
      expect(
        codingSwiftPickScheme(
          schemes: const ['AppTests', 'App', 'Other'],
          preferred: null,
          containerName: 'App.xcworkspace',
        ),
        'App',
      );
      expect(
        codingSwiftPickScheme(
          schemes: const ['AppTests', 'Feature'],
          preferred: 'missing',
          containerName: null,
        ),
        'Feature',
      );
    });

    test('iOS の pbxproj は Simulator を先に試す', () {
      final dest = codingSwiftDestinationCandidates(
        'IPHONEOS_DEPLOYMENT_TARGET = 17.0;',
      );
      expect(dest.first, 'generic/platform=iOS Simulator');
    });

    test('macOS の pbxproj は macOS destination', () {
      final dest = codingSwiftDestinationCandidates(
        'MACOSX_DEPLOYMENT_TARGET = 14.0;',
      );
      expect(dest.first, 'platform=macOS,arch=arm64');
    });

    test('destination 不一致のログだけ次を試す', () {
      expect(
        codingXcodeBuildDestinationRejected(
          'xcodebuild: error: Unable to find a destination matching the provided destination specifier',
        ),
        isTrue,
      );
      expect(
        codingXcodeBuildDestinationRejected(
          "App/ContentView.swift:3:5: error: cannot find 'Foo' in scope",
        ),
        isFalse,
      );
    });

    test('ビルドログはエラー行と相対パスに寄せる', () {
      final log = codingXcodeBuildLog(
        '/Users/me/App/ContentView.swift:4:1: error: boom\n'
        '    ^\n'
        'note: quiet\n'
        '** BUILD FAILED **\n',
        workspaceRoot: '/Users/me',
      );
      expect(log, contains('App/ContentView.swift:4:1: error: boom'));
      expect(log, isNot(contains('/Users/me/')));
      expect(log, contains('** BUILD FAILED **'));
    });

    test('workspace のプロジェクト参照から Pods を除く', () {
      const xml = '''
<Workspace>
  <FileRef location = "group:App.xcodeproj"></FileRef>
  <FileRef location = "group:Pods/Pods.xcodeproj"></FileRef>
</Workspace>
''';
      expect(
        codingXcworkspaceProjectRef(xml: xml, scheme: 'App'),
        'App.xcodeproj',
      );
    });

    test('ビルド引数は署名を切る', () {
      expect(
        codingXcodeBuildArgs(
          workspace: true,
          containerName: 'App.xcworkspace',
          scheme: 'App',
          destination: 'generic/platform=iOS Simulator',
        ),
        containsAll([
          '-workspace',
          'App.xcworkspace',
          'CODE_SIGNING_ALLOWED=NO',
          'build',
        ]),
      );
    });
  });

  group('ターゲットへの追加', () {
    test('既存グループの新規 Swift を Sources に足す', () {
      final added = codingEnsureXcodeTargetMembership(
        projectText: _classicProject,
        relativePath: 'App/NewView.swift',
        preferredTargetName: 'App',
      );
      expect(added.kind, CodingXcodeMembershipKind.added, reason: added.detail);
      expect(added.text, contains('NewView.swift'));
      expect(added.text, contains('NewView.swift in Sources'));
      final again = codingEnsureXcodeTargetMembership(
        projectText: added.text,
        relativePath: 'App/NewView.swift',
      );
      expect(again.kind, CodingXcodeMembershipKind.unchanged);
    });

    test('無いフォルダはグループを作ってから足す', () {
      final added = codingEnsureXcodeTargetMembership(
        projectText: _classicProject,
        relativePath: 'App/Views/NewView.swift',
      );
      expect(added.kind, CodingXcodeMembershipKind.added);
      expect(added.text, contains('path = Views;'));
      expect(added.text, contains('NewView.swift'));
    });

    test('synchronized root の配下は書き換えない', () {
      final result = codingEnsureXcodeTargetMembership(
        projectText: _synchronizedProject,
        relativePath: 'App/NewView.swift',
      );
      expect(result.kind, CodingXcodeMembershipKind.synchronized);
      expect(result.text, _synchronizedProject);
    });

    test('ディスク上の xcodeproj に書き戻す', () async {
      final root = await Directory.systemTemp.createTemp('lmcode_xcode_');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final proj = Directory(p.join(root.path, 'App.xcodeproj'));
      await proj.create();
      await File(p.join(proj.path, 'project.pbxproj')).writeAsString(
        _classicProject,
      );
      final note = await codingEnsureSwiftTargetMembership(
        workspaceRoot: root.path,
        relativePath: 'App/NewView.swift',
      );
      expect(note, contains('ターゲットに追加'));
      final text = await File(
        p.join(proj.path, 'project.pbxproj'),
      ).readAsString();
      expect(text, contains('NewView.swift'));
    });
  });

  group('前段ビルドの分岐', () {
    CodingFlutterVerifyInput input({
      required CodingFlutterVerifyPhase phase,
      required CodingWorkspaceKind kind,
      int? exitCode,
      bool buildOnly = false,
      bool auto = true,
      bool verifyRequested = false,
      int setsUsed = 0,
    }) {
      return CodingFlutterVerifyInput(
        phase: phase,
        kind: kind,
        autoApplyEnabled: auto,
        updatesAppliedThisCycle: 1,
        updatesAppliedThisSet: 1,
        pendingAdd: false,
        setsUsed: setsUsed,
        exitCode: exitCode,
        verifyRequested: verifyRequested,
        buildOnly: buildOnly,
      );
    }

    test('Swift はビルド成功で終わり、test に進まない', () {
      final after = CodingFlutterVerifyPolicy.decide(
        input(
          phase: CodingFlutterVerifyPhase.afterTurn,
          kind: CodingWorkspaceKind.swiftXcode,
          buildOnly: true,
        ),
      );
      expect(after.action, CodingFlutterVerifyAction.runAnalyze);
      final done = CodingFlutterVerifyPolicy.decide(
        input(
          phase: CodingFlutterVerifyPhase.afterAnalyze,
          kind: CodingWorkspaceKind.swiftXcode,
          buildOnly: true,
          exitCode: 0,
        ),
      );
      expect(done.action, CodingFlutterVerifyAction.success);
    });

    test('Swift のビルド失敗は修正へ進む', () {
      final failed = CodingFlutterVerifyPolicy.decide(
        input(
          phase: CodingFlutterVerifyPhase.afterAnalyze,
          kind: CodingWorkspaceKind.swiftXcode,
          buildOnly: true,
          exitCode: 65,
        ),
      );
      expect(failed.action, CodingFlutterVerifyAction.startFix);
    });

    test('Flutter の analyze 成功は今までどおり test', () {
      final next = CodingFlutterVerifyPolicy.decide(
        input(
          phase: CodingFlutterVerifyPhase.afterAnalyze,
          kind: CodingWorkspaceKind.flutter,
          exitCode: 0,
        ),
      );
      expect(next.action, CodingFlutterVerifyAction.runTest);
    });

    test('Python は検証しない', () {
      final skip = CodingFlutterVerifyPolicy.decide(
        input(
          phase: CodingFlutterVerifyPhase.afterTurn,
          kind: CodingWorkspaceKind.python,
        ),
      );
      expect(skip.action, CodingFlutterVerifyAction.skip);
    });

    test('流れの説明は Swift だとビルドだけで test を出さない', () {
      final flow = CodingAgentFlow.build(
        CodingAgentFlowInput(
          actions: const [CodingPromptAction.expectFixProposal],
          draft: 'ボタンを足して',
          kind: CodingWorkspaceKind.swiftXcode,
          autoApply: true,
          autoAllowReadFile: false,
          maxVerifySets: 3,
        ),
      );
      expect(
        flow.steps.map((step) => step.kind),
        isNot(contains(CodingFlowStepKind.test)),
      );
      expect(
        flow.steps.map((step) => step.title).join('\n'),
        contains('ビルド'),
      );
      expect(flow.verdict.verifies, CodingFlowVerifies.yes);
      expect(flow.headline, contains('ビルド'));
    });

    test('進行表示は build のとき test 段階を出さない', () {
      const progress = CodingAgentProgress(CodingAgentPhase.analyze);
      expect(
        progress.stages(verifyExpected: true, buildOnly: true),
        [
          CodingAgentPhase.generate,
          CodingAgentPhase.apply,
          CodingAgentPhase.analyze,
        ],
      );
    });
  });

  test('スキームの記憶はワークスペースパスごと', () async {
    final dir = await Directory.systemTemp.createTemp('lmcode_scheme_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = CodingXcodeSelectionStore(directoryOverride: dir.path);
    await store.writeScheme('/tmp/App', 'App');
    expect(await store.readScheme('/tmp/App'), 'App');
    expect(await store.readScheme('/tmp/Other'), isNull);
  });
}

const _classicProject = '''
// !\$*UTF8*\$!
{
	archiveVersion = 1;
	objectVersion = 56;
	objects = {

/* Begin PBXBuildFile section */
		444444444444444444444444 /* App.swift in Sources */ = {isa = PBXBuildFile; fileRef = 333333333333333333333333 /* App.swift */; };
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
		333333333333333333333333 /* App.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = App.swift; sourceTree = "<group>"; };
		888888888888888888888888 /* App.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; path = App.app; sourceTree = BUILT_PRODUCTS_DIR; };
/* End PBXFileReference section */

/* Begin PBXGroup section */
		111111111111111111111111 = {
			isa = PBXGroup;
			children = (
				222222222222222222222222 /* App */,
			);
			sourceTree = "<group>";
		};
		222222222222222222222222 /* App */ = {
			isa = PBXGroup;
			children = (
				333333333333333333333333 /* App.swift */,
			);
			path = App;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		666666666666666666666666 /* App */ = {
			isa = PBXNativeTarget;
			buildPhases = (
				555555555555555555555555 /* Sources */,
			);
			name = App;
			productName = App;
			productReference = 888888888888888888888888 /* App.app */;
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		777777777777777777777777 /* Project object */ = {
			isa = PBXProject;
			mainGroup = 111111111111111111111111;
			targets = (
				666666666666666666666666 /* App */,
			);
		};
/* End PBXProject section */

/* Begin PBXSourcesBuildPhase section */
		555555555555555555555555 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			files = (
				444444444444444444444444 /* App.swift in Sources */,
			);
		};
/* End PBXSourcesBuildPhase section */
	};
	rootObject = 777777777777777777777777 /* Project object */;
}
''';

const _synchronizedProject = '''
// !\$*UTF8*\$!
{
	archiveVersion = 1;
	objectVersion = 63;
	objects = {

/* Begin PBXFileSystemSynchronizedRootGroup section */
		AAAAAAAAAAAAAAAAAAAAAAAA /* App */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = App;
			sourceTree = "<group>";
		};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXGroup section */
		111111111111111111111111 = {
			isa = PBXGroup;
			children = (
				AAAAAAAAAAAAAAAAAAAAAAAA /* App */,
			);
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		666666666666666666666666 /* App */ = {
			isa = PBXNativeTarget;
			buildPhases = (
				555555555555555555555555 /* Sources */,
			);
			fileSystemSynchronizedGroups = (
				AAAAAAAAAAAAAAAAAAAAAAAA /* App */,
			);
			name = App;
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		777777777777777777777777 /* Project object */ = {
			isa = PBXProject;
			mainGroup = 111111111111111111111111;
		};
/* End PBXProject section */

/* Begin PBXSourcesBuildPhase section */
		555555555555555555555555 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			files = (
			);
		};
/* End PBXSourcesBuildPhase section */
	};
	rootObject = 777777777777777777777777;
}
''';
