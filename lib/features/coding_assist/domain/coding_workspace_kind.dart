import 'dart:io';

import 'package:path/path.dart' as p;

import 'coding_completion_prompt.dart';
import 'coding_custom_prompt_id.dart';
import 'coding_custom_prompts.dart';
import 'coding_library_docs.dart';
import 'coding_patch_prompt.dart';
import 'coding_prompt_priority.dart';
import 'coding_read_prompt.dart';
import 'coding_tool_loop_guard.dart';

/// S16 ワークスペースの開発プロファイル。
enum CodingWorkspaceKind {
  /// `pubspec.yaml` がある（第一ターゲット）。
  flutter,

  /// `.xcodeproj` / `.xcworkspace` / `Package.swift` がある。
  swiftXcode,

  /// React（`package.json`＋JSX/TSX、または Next 等の設定）。
  react,

  /// Android（Java / Kotlin）。`settings.gradle(.kts)` / `AndroidManifest.xml` 等。
  android,

  /// ルート直下の `platformio.ini`。
  platformio,

  /// `pyproject.toml` / `requirements.txt` / `setup.py` / `Pipfile` がある。
  python,

  /// 小説執筆（`.lmcode-novel` マーカー、または「小説ワークスペースとして開く」）。
  novel,

  /// 上記以外。
  generic,
}

/// ルート検出とプロファイル別 system prompt（S16）。
abstract final class CodingWorkspaceKindDetect {
  /// 小説ワークスペースのルートマーカー（空ファイルでよい）。
  static const novelMarkerFileName = '.lmcode-novel';

  static const _pythonRootMarkers = <String>{
    'pyproject.toml',
    'requirements.txt',
    'setup.py',
    'setup.cfg',
    'Pipfile',
  };

  /// React / Next 系のルート設定ファイル。
  static const _reactRootConfigMarkers = <String>{
    'next.config.js',
    'next.config.mjs',
    'next.config.cjs',
    'next.config.ts',
    'remix.config.js',
    'remix.config.mjs',
  };

  /// 索引のパス一覧から判定。`pubspec.yaml` があれば Flutter 優先（`ios/` 同梱対策）。
  /// 優先順: novel（`.lmcode-novel`）→ Flutter → Swift/Xcode → React → Android → PlatformIO → Python → generic。
  static CodingWorkspaceKind fromLists({
    required List<String> relativeFiles,
    required List<String> relativeDirectories,
  }) {
    if (relativeFiles.contains(novelMarkerFileName)) {
      return CodingWorkspaceKind.novel;
    }
    if (relativeFiles.contains('pubspec.yaml')) {
      return CodingWorkspaceKind.flutter;
    }
    if (relativeFiles.contains('Package.swift')) {
      return CodingWorkspaceKind.swiftXcode;
    }
    for (final d in relativeDirectories) {
      final name = p.basename(d);
      if (name.endsWith('.xcodeproj') || name.endsWith('.xcworkspace')) {
        return CodingWorkspaceKind.swiftXcode;
      }
    }
    for (final f in relativeFiles) {
      if (f.endsWith('.swift')) {
        return CodingWorkspaceKind.swiftXcode;
      }
    }
    if (_looksLikeReact(relativeFiles)) {
      return CodingWorkspaceKind.react;
    }
    if (_looksLikeAndroid(relativeFiles)) {
      return CodingWorkspaceKind.android;
    }
    if (relativeFiles.contains('platformio.ini')) {
      return CodingWorkspaceKind.platformio;
    }
    for (final marker in _pythonRootMarkers) {
      if (relativeFiles.contains(marker)) {
        return CodingWorkspaceKind.python;
      }
    }
    // ルート直下に .py があり、他マーカーが無い場合も Python 扱い
    final hasRootPy = relativeFiles.any(
      (f) => !f.contains('/') && f.endsWith('.py'),
    );
    if (hasRootPy) return CodingWorkspaceKind.python;
    return CodingWorkspaceKind.generic;
  }

  static bool _looksLikeReact(List<String> relativeFiles) {
    for (final marker in _reactRootConfigMarkers) {
      if (relativeFiles.contains(marker)) return true;
    }
    final hasPackageJson = relativeFiles.contains('package.json');
    if (!hasPackageJson) return false;
    return relativeFiles.any((f) => f.endsWith('.tsx') || f.endsWith('.jsx'));
  }

  /// Android / Gradle（Java・Kotlin）系。
  static bool _looksLikeAndroid(List<String> relativeFiles) {
    if (relativeFiles.any(
      (f) => f == 'AndroidManifest.xml' || f.endsWith('/AndroidManifest.xml'),
    )) {
      return true;
    }
    if (relativeFiles.contains('settings.gradle') ||
        relativeFiles.contains('settings.gradle.kts')) {
      return true;
    }
    final hasRootBuildGradle =
        relativeFiles.contains('build.gradle') ||
        relativeFiles.contains('build.gradle.kts');
    if (!hasRootBuildGradle) return false;
    return relativeFiles.any((f) => f.endsWith('.kt') || f.endsWith('.java'));
  }

  /// ルート直下だけ見て判定（走査前・単体テスト用）。
  static Future<CodingWorkspaceKind> fromRoot(String rootPath) async {
    final root = Directory(rootPath);
    if (!await root.exists()) return CodingWorkspaceKind.generic;
    var hasPubspec = false;
    var hasSwiftMarker = false;
    var hasPythonMarker = false;
    var hasRootPy = false;
    var hasReactConfig = false;
    var hasPackageJson = false;
    var hasReactDepInPackageJson = false;
    var hasRootJsxTsx = false;
    var hasAndroidMarker = false;
    var hasRootBuildGradle = false;
    var hasRootKtJava = false;
    var hasNovelMarker = false;
    var hasPlatformioIni = false;
    try {
      await for (final entity in root.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (entity is File && name == 'pubspec.yaml') {
          hasPubspec = true;
        } else if (entity is File && name == novelMarkerFileName) {
          hasNovelMarker = true;
        } else if (entity is File && name == 'Package.swift') {
          hasSwiftMarker = true;
        } else if (entity is Directory &&
            (name.endsWith('.xcodeproj') || name.endsWith('.xcworkspace'))) {
          hasSwiftMarker = true;
        } else if (entity is File && _reactRootConfigMarkers.contains(name)) {
          hasReactConfig = true;
        } else if (entity is File && name == 'package.json') {
          hasPackageJson = true;
          try {
            final text = await File(entity.path).readAsString();
            if (_packageJsonMentionsReact(text)) {
              hasReactDepInPackageJson = true;
            }
          } catch (_) {}
        } else if (entity is File &&
            (name.endsWith('.tsx') || name.endsWith('.jsx'))) {
          hasRootJsxTsx = true;
        } else if (entity is File &&
            (name == 'settings.gradle' ||
                name == 'settings.gradle.kts' ||
                name == 'AndroidManifest.xml')) {
          hasAndroidMarker = true;
        } else if (entity is File &&
            (name == 'build.gradle' || name == 'build.gradle.kts')) {
          hasRootBuildGradle = true;
        } else if (entity is File &&
            (name.endsWith('.kt') || name.endsWith('.java'))) {
          hasRootKtJava = true;
        } else if (entity is File && name == 'platformio.ini') {
          hasPlatformioIni = true;
        } else if (entity is File && _pythonRootMarkers.contains(name)) {
          hasPythonMarker = true;
        } else if (entity is File && name.endsWith('.py')) {
          hasRootPy = true;
        }
      }
    } catch (_) {
      return CodingWorkspaceKind.generic;
    }
    // 小説マーカーは明示オープンの痕跡。他コード系より優先。
    if (hasNovelMarker) return CodingWorkspaceKind.novel;
    if (hasPubspec) return CodingWorkspaceKind.flutter;
    if (hasSwiftMarker) return CodingWorkspaceKind.swiftXcode;
    if (hasReactConfig ||
        hasReactDepInPackageJson ||
        (hasPackageJson && hasRootJsxTsx)) {
      return CodingWorkspaceKind.react;
    }
    if (hasAndroidMarker || (hasRootBuildGradle && hasRootKtJava)) {
      return CodingWorkspaceKind.android;
    }
    if (hasPlatformioIni) return CodingWorkspaceKind.platformio;
    if (hasPythonMarker || hasRootPy) return CodingWorkspaceKind.python;
    return CodingWorkspaceKind.generic;
  }

  /// 小説ワークスペースとして開くときにルートへマーカーを書く。
  static Future<void> ensureNovelMarker(String rootPath) async {
    final file = File(p.join(rootPath, novelMarkerFileName));
    if (await file.exists()) return;
    try {
      await file.writeAsString(
        '# LMCode novel workspace\n',
        flush: true,
      );
    } catch (_) {}
  }

  /// `package.json` 本文に react 依存の気配があるか（軽量ヒューリスティック）。
  static bool _packageJsonMentionsReact(String text) {
    // "react" / "react-dom" / "next" を依存キーとしてざっくり検出
    return RegExp(r'''["'](react|react-dom|next)["']\s*:''').hasMatch(text);
  }

  static String displayLabel(CodingWorkspaceKind kind) => switch (kind) {
    CodingWorkspaceKind.flutter => 'Flutter',
    CodingWorkspaceKind.swiftXcode => 'Xcode / Swift',
    CodingWorkspaceKind.react => 'React',
    CodingWorkspaceKind.android => 'Android (Java/Kotlin)',
    CodingWorkspaceKind.platformio => 'PlatformIO (C/C++)',
    CodingWorkspaceKind.python => 'Python',
    CodingWorkspaceKind.novel => '小説',
    CodingWorkspaceKind.generic => '汎用',
  };

  /// Flutter の機能追加・修正で、`test/` に回帰テストを同梱する指示（組み込み既定）。
  static const flutterRegressionTestRuleBuiltIn = '''
Flutter の回帰テスト（Flutter ワークスペースで、Dart の振る舞いを追加または修正するときだけ）:
- 実装と同じ応答で test/ の *_test.dart も追加または更新する。一部の修正で他の機能が壊れないことを、あとから走る flutter test で見つける
- 出す前に list_dir または grep で test/ を見る。対象の *_test.dart があれば Update File、無ければ Add File。${CodingReadPrompt.searchOnlyWhenAllowed}
- 配置は lib に合わせる（lib/features/foo/bar.dart → test/features/foo/bar_test.dart）。ファイル名だけは不可
- テストするのは今回変える振る舞いと、その変更で壊れうる隣接の振る舞い
- import は package:flutter_test とテスト対象。pubspec.yaml にパッケージ行を足さない
- 新規ファイルは Add File（+ のみ、直前に 配置先:）。既存テスト関数の修正は 1 Patch = 関数1つ
- コメント・文書・プロンプト文言だけ、テスト自身だけの修正、文法エラーだけで振る舞いが変わらないときは、新しいテストを足さない
''';

  /// Flutter の機能追加・修正で、`test/` に回帰テストを同梱する指示。
  /// 平文送信は system に、＋メニューの実装系は user 側にも載せる。
  static String get flutterRegressionTestRule => CodingCustomPrompts.apply(
        CodingCustomPromptId.flutterRegression,
        flutterRegressionTestRuleBuiltIn,
      );

  static CodingCustomPromptId systemPromptId(CodingWorkspaceKind kind) =>
      switch (kind) {
        CodingWorkspaceKind.flutter => CodingCustomPromptId.systemFlutter,
        CodingWorkspaceKind.swiftXcode => CodingCustomPromptId.systemSwiftXcode,
        CodingWorkspaceKind.react => CodingCustomPromptId.systemReact,
        CodingWorkspaceKind.android => CodingCustomPromptId.systemAndroid,
        CodingWorkspaceKind.platformio => CodingCustomPromptId.systemPlatformio,
        CodingWorkspaceKind.python => CodingCustomPromptId.systemPython,
        CodingWorkspaceKind.novel => CodingCustomPromptId.systemNovel,
        CodingWorkspaceKind.generic => CodingCustomPromptId.systemGeneric,
      };

  /// Agent 用 system prompt 本文（ワークスペースパス／樹は呼び出し側で追記）。
  ///
  /// [applyCustom] が false のときは組み込み既定のみ（S17 の「デフォルト」表示用）。
  static String systemPrompt(
    CodingWorkspaceKind kind, {
    bool applyCustom = true,
  }) {
    if (applyCustom) {
      final override = CodingCustomPrompts.overrideOf(systemPromptId(kind));
      if (override != null) return override;
    }
    return _builtInSystemPrompt(
      kind,
      regression: applyCustom
          ? flutterRegressionTestRule
          : flutterRegressionTestRuleBuiltIn,
    );
  }

  static String _promptBody({
    required String roleLine,
    required String listDirExample,
    required String readFileExample,
    required String grepPathExample,
    required String updateFileExample,
    required String pathNotes,
  }) =>
      '''
$roleLine
ビルドやターミナルは実行できません。コードの調査と編集案のみ担当します。

ツールを使うときは必ず次のフェンスだけを出力してください（他の説明の前後に置いてよい）:
```tool
{"name":"list_dir","args":{"path":"$listDirExample"}}
```
```tool
{"name":"read_file","args":{"path":"$readFileExample"}}
```
```tool
{"name":"grep","args":{"pattern":"ClassName","path":"$grepPathExample"}}
```
grep の pattern は**既定でリテラル**（部分一致）。正規表現が必要なときだけ `"regex":true` を付ける。

ファイル変更案は次の形式のみ（カードに出します。自動実行 ON ならアプリが Update と Add を書き、OFF なら人が適用／作成します）:
${CodingPatchPrompt.updateExamples(updateFileExample, insert: false)}

任意で ```tool の propose_patch（args.input に上記 Begin/End 全文）でも同じカードになる。調査ツール（read_file 等）と混ぜない。

${CodingCompletionPrompt.glossary}
${CodingPromptPriority.rules}
注意:
- ワークスペースはユーザーが開いたフォルダ直下（相対パス。例: README.md, $readFileExample）
- ファイルの有無は推測しない。無い／読めないと言う前に list_dir・grep・read_file を使う
- ツールが「候補」を返したら、その相対パスを使ってやり直す
- 1回の応答に書くツールは$codingToolCallsPerReply件まで。同じ呼び出しを2回書かない（アプリは2回目を実行しない）。語を変えた grep を並べ続けず、ヒットしたファイルを読んで先へ進む
- 【ツールの記録】にある呼び出しは実行済み。もう一度呼ばず、その結果を使う
- 同一相対パスの read_file が連続3回失敗（本文が返らない）したら、そのパスは再試行せず tool を出さず中断する。回数はパスごと（read_file 全体の3回ではない。別パスは数えない。そのパスで成功したら回数は戻す）
- ${CodingCompletionPrompt.interruptForm}
- ユーザー発言に【開いているファイル: 相対パス】があるパスは、その本文を正とし read_file しない。載っていないパスだけ read_file してよい
$pathNotes
- `.pbxproj` の深い編集はしない

${CodingPatchPrompt.rules()}

${CodingPromptPriority.selfCheck(CodingPatchPrompt.checkItems(), when: 'Patch を出す前')}

思考モードでもルールの逐条照合や長考は不要。「出す前の確認」だけを1回行い、すぐに tool か完了の形へ進む。日本語で簡潔に。
絵文字・顔文字・装飾記号は使わない。
''';

  /// ＋メニューのパス例。Flutter 以外に `lib/` を出さない。
  static CodingWorkspacePathSamples samplesFor(
    CodingWorkspaceKind kind,
  ) => switch (kind) {
    CodingWorkspaceKind.flutter => const CodingWorkspacePathSamples(
      addFile: 'lib/features/foo/foo_service.dart',
      updateFile: 'lib/foo.dart',
      layoutHint: '既存の features／domain／data 等の並び',
      bareName: 'foo.dart',
      usesFlutterTests: true,
    ),
    CodingWorkspaceKind.swiftXcode => const CodingWorkspacePathSamples(
      addFile: 'App/Views/ContentView.swift',
      updateFile: 'App/ContentView.swift',
      layoutHint:
          '既存の Swift の並び（App、Sources、プロジェクト名と同じフォルダ）。lib/ や test/ や features/ は使わない',
      bareName: 'ContentView.swift',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.react => const CodingWorkspacePathSamples(
      addFile: 'src/components/Example.tsx',
      updateFile: 'src/App.tsx',
      layoutHint: '既存の src／app／components の並び。lib/ や test/ の Dart 配置は使わない',
      bareName: 'Example.tsx',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.android => const CodingWorkspacePathSamples(
      addFile: 'app/src/main/java/com/example/MainActivity.kt',
      updateFile: 'app/src/main/java/com/example/MainActivity.kt',
      layoutHint: '既存の app/src 配下。lib/ や features/ の Dart 配置は使わない',
      bareName: 'MainActivity.kt',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.platformio => const CodingWorkspacePathSamples(
      addFile: 'src/main.cpp',
      updateFile: 'src/main.cpp',
      layoutHint: '既存の src／include／lib の並び。Dart の lib/ や test/ は使わない',
      bareName: 'main.cpp',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.python => const CodingWorkspacePathSamples(
      addFile: 'src/app/main.py',
      updateFile: 'src/app/main.py',
      layoutHint: '既存の src／tests の並び。lib/ の Dart 配置は使わない',
      bareName: 'main.py',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.novel => const CodingWorkspacePathSamples(
      addFile: 'chapters/01.txt',
      updateFile: 'chapters/01.txt',
      layoutHint: '既存の章立て・フォルダ並び。lib/ は使わない',
      bareName: '01.txt',
      usesFlutterTests: false,
    ),
    CodingWorkspaceKind.generic => const CodingWorkspacePathSamples(
      addFile: 'src/foo/bar.txt',
      updateFile: 'src/example.txt',
      layoutHint: 'list_dir で見えた既存の並び。lib/ を既定にしない',
      bareName: 'bar.txt',
      usesFlutterTests: false,
    ),
  };

  static String symbolToolsFor(
    CodingWorkspaceKind kind, {
    bool applyCustom = true,
  }) {
    final builtIn = kind == CodingWorkspaceKind.flutter
        ? symbolToolsPromptBuiltIn
        : symbolToolsPromptBuiltIn.replaceAll(
            'lib/example.dart',
            samplesFor(kind).updateFile,
          );
    if (!applyCustom) return builtIn;
    return CodingCustomPrompts.apply(
      CodingCustomPromptId.symbolTools,
      builtIn,
    );
  }

  /// 言語サーバ起動時だけ system に足す（S16 検討: シンボル探索）。
  static const symbolToolsPromptBuiltIn = '''
シンボル探索（起動中の言語サーバのみ。失敗したら list_dir / read_file / grep）:
```tool
{"name":"file_outline","args":{"path":"lib/example.dart"}}
```
```tool
{"name":"workspace_symbol","args":{"query":"ClassName"}}
```
```tool
{"name":"hover","args":{"path":"lib/example.dart","line":10,"symbol":"Provider"}}
```
```tool
{"name":"go_to_definition","args":{"path":"lib/example.dart","line":10,"symbol":"methodName"}}
```
```tool
{"name":"find_references","args":{"path":"lib/example.dart","line":10,"symbol":"methodName"}}
```
- 外部パッケージ／SDK の API は学習データで推測しない。fetch_library_docs が使えるときは、先にそれで使い方を取り、そのあと import や呼び出しの上で hover（シグネチャ・doc）または go_to_definition（定義抜粋）で確認する。使えないときは hover または go_to_definition を先に使う
- 影響範囲は find_references。同名の別シンボルやコメントは返さない
- 編集する関数の原文は read_file。参照一覧だけでは - 行を作らない
- line は 1 始まり。symbol はその行にある識別子。column は 1 始まりで任意
''';

  /// 版付き公式 docs（ローカル優先・ネット補完）。設定 ON のとき system に足す。
  static String libraryDocsToolsFor() => codingLibraryDocsToolPromptBuiltIn;

  /// 互換エイリアス（組み込み既定）。
  static const symbolToolsPrompt = symbolToolsPromptBuiltIn;

  static String _builtInSystemPrompt(
    CodingWorkspaceKind kind, {
    required String regression,
  }) =>
      switch (kind) {
        CodingWorkspaceKind.flutter => _promptBody(
            roleLine:
                'あなたは Flutter（iOS/Android）開発向けのローカル・コーディングアシスタントです。',
            listDirExample: 'lib',
            readFileExample: 'lib/main.dart',
            grepPathExample: 'lib',
            updateFileExample: 'lib/example.dart',
            pathNotes:
                '- ルートの README.md / pubspec.yaml も対象。無いと決めつけない\n'
                '- 優先候補: pubspec.yaml、lib/**、test/**\n'
                '$regression',
          ),
        CodingWorkspaceKind.swiftXcode => _promptBody(
            roleLine:
                'あなたは Xcode（Swift / SwiftUI / UIKit）開発向けのローカル・コーディングアシスタントです。'
                '書き込み後のビルドはアプリが実行します。シミュレータの操作はしません。',
            listDirExample: 'Sources',
            readFileExample: 'Sources/App/ContentView.swift',
            grepPathExample: 'Sources',
            updateFileExample: 'Sources/App/ContentView.swift',
            pathNotes:
                '- ルートの README.md / Package.swift / Info.plist も対象。無いと決めつけない\n'
                '- 優先候補: Package.swift、Sources/**、App/**、プロジェクト名と同じフォルダ/**/*.swift\n'
                '- 新規ファイルはディレクトリ付き（例: App/ContentView.swift や プロジェクト名/ContentView.swift）。ファイル名だけは不可\n'
                '- ワークスペースのフォルダ名と同じ先頭ディレクトリは残す。落とすとファイル名だけになる\n'
                '- Package.swift だけなら新規 Swift は Sources/ 配下（swift build が拾う）\n'
                '- Xcode プロジェクトの新規 .swift は既存のソースフォルダに置く。アプリがターゲットへ足す。.pbxproj は編集しない\n'
                '- lib/ や test/ や pubspec.yaml は Flutter 用。Swift では使わない',
          ),
        CodingWorkspaceKind.react => _promptBody(
            roleLine:
                'あなたは React（React / Next.js / Vite 等）開発向けのローカル・コーディングアシスタントです。'
                'npm install・ビルド・開発サーバ起動は対象外です。',
            listDirExample: 'src',
            readFileExample: 'src/App.tsx',
            grepPathExample: 'src',
            updateFileExample: 'src/App.tsx',
            pathNotes:
                '- ルートの README.md / package.json / tsconfig.json も対象。無いと決めつけない\n'
                '- 優先候補: package.json、src/**、app/**、pages/**、components/**、*.tsx／*.jsx\n'
                '- node_modules / .next / dist は除外済みのことが多い',
          ),
        CodingWorkspaceKind.android => _promptBody(
            roleLine:
                'あなたは Android（Java / Kotlin）開発向けのローカル・コーディングアシスタントです。'
                'Gradle ビルド・エミュレータ起動は対象外です。',
            listDirExample: 'app/src/main',
            readFileExample: 'app/src/main/java/com/example/MainActivity.kt',
            grepPathExample: 'app/src',
            updateFileExample: 'app/src/main/java/com/example/MainActivity.kt',
            pathNotes:
                '- ルートの README.md / settings.gradle(.kts) / build.gradle(.kts) / gradle.properties も対象。無いと決めつけない\n'
                '- 優先候補: AndroidManifest.xml、app/src/**、*.kt／*.java、app/build.gradle(.kts)\n'
                '- .gradle / build / .cxx は除外済みのことが多い',
          ),
        CodingWorkspaceKind.platformio => _promptBody(
            roleLine:
                'あなたは PlatformIO（C/C++）開発向けのローカル・コーディングアシスタントです。'
                'ビルド・書き込み・シリアルモニタはアプリのターミナルが実行します。',
            listDirExample: 'src',
            readFileExample: 'src/main.cpp',
            grepPathExample: 'src',
            updateFileExample: 'src/main.cpp',
            pathNotes:
                '- ルートの README.md / platformio.ini も対象。無いと決めつけない\n'
                '- 優先候補: platformio.ini、src/**、include/**、lib/**\n'
                '- .pio はビルド成果物。編集しない\n'
                '- Dart の lib/ や test/ の配置は使わない',
          ),
        CodingWorkspaceKind.python => _promptBody(
            roleLine:
                'あなたは Python 開発向けのローカル・コーディングアシスタントです。'
                'pip install・仮想環境作成・テスト実行は対象外です。',
            listDirExample: 'src',
            readFileExample: 'src/app/main.py',
            grepPathExample: 'src',
            updateFileExample: 'src/app/main.py',
            pathNotes:
                '- ルートの README.md / pyproject.toml / requirements.txt / setup.py も対象。無いと決めつけない\n'
                '- 優先候補: pyproject.toml、requirements.txt、src/**、tests/**、*.py\n'
                '- __pycache__ / .venv は除外済みのことが多い',
          ),
        CodingWorkspaceKind.novel => _promptBody(
            roleLine:
                'あなたは小説執筆向けのローカル・アシスタントです。'
                '原稿は主に .txt。ルビは小説家になろう記法（|漢字《かんじ》）を使う。',
            listDirExample: 'chapters',
            readFileExample: 'chapters/01.txt',
            grepPathExample: 'chapters',
            updateFileExample: 'chapters/01.txt',
            pathNotes:
                '- ルートの README.md / .lmcode-novel も対象。無いと決めつけない\n'
                '- 優先候補: *.txt、chapters/**、notes/**\n'
                '- プログラムの lib/ やテストは対象外。地の文とセリフの空行・字下げは既存原稿に合わせる\n'
                '- 文書向けは節単位の文脈 hunk でよい。Begin/End Patch 形式は守る。置換範囲は書かない',
          ),
        CodingWorkspaceKind.generic => _promptBody(
            roleLine: 'あなたはローカル・コーディングアシスタントです。',
            listDirExample: '.',
            readFileExample: 'README.md',
            grepPathExample: '.',
            updateFileExample: 'src/example.txt',
            pathNotes:
                '- ルートの README.md も対象。無いと決めつけない\n'
                '- 新規ファイルはディレクトリ付き。ファイル名だけは不可。lib/ を既定にしない',
          ),
      };
}

/// ＋メニューがパス例に使う、ワークスペース種別ごとの見本。
final class CodingWorkspacePathSamples {
  const CodingWorkspacePathSamples({
    required this.addFile,
    required this.updateFile,
    required this.layoutHint,
    required this.bareName,
    required this.usesFlutterTests,
  });

  final String addFile;
  final String updateFile;
  final String layoutHint;
  final String bareName;
  final bool usesFlutterTests;
}
