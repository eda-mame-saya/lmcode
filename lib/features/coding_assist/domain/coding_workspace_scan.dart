import 'dart:io';

import 'package:path/path.dart' as p;

import 'coding_unsaved_backup.dart';
import 'coding_workspace_kind.dart';

/// ワークスペース走査（S16）。Flutter / Xcode(Swift) / React / Android / Python 共通除外＋テキスト拡張。
abstract final class CodingWorkspaceScan {
  static const maxListedFiles = 5000;
  static const maxTreeLines = 400;

  static const excludedDirNames = <String>{
    '.git',
    '.dart_tool',
    'build',
    '.idea',
    'Pods',
    '.symlinks',
    '.gradle',
    'node_modules',
    '.flutter-plugins-dependencies',
    // Xcode / SPM
    'DerivedData',
    'xcuserdata',
    '.swiftpm',
    // React / JS
    '.next',
    'dist',
    'coverage',
    '.turbo',
    '.cache',
    '.parcel-cache',
    '.vercel',
    // PlatformIO
    '.pio',
    // Android / NDK
    '.cxx',
    '.externalNativeBuild',
    'captures',
    // Python
    '__pycache__',
    '.venv',
    'venv',
    '.mypy_cache',
    '.pytest_cache',
    '.ruff_cache',
    '.tox',
    '.eggs',
    'htmlcov',
    // 未保存エディタの退避。ツリーには出さない（走査側で skipped にも載せない）。
    CodingUnsavedBackup.directoryName,
  };

  /// パス単位の除外（ディレクトリ名だけでは足りない例）。
  static const excludedRelativeDirs = <String>{'Carthage/Build'};

  static const excludedFileNames = <String>{
    '.flutter-plugins',
    '.flutter-plugins-dependencies',
    '.packages',
  };

  static const textExtensions = <String>{
    'dart',
    'yaml',
    'yml',
    'json',
    'jsonc',
    'jsonl',
    'csv',
    'tsv',
    'md',
    'mdc',
    'markdown',
    'mdx',
    'txt',
    'log',
    'xml',
    'xhtml',
    'htm',
    'html',
    'gradle',
    'kts',
    'kt',
    'java',
    'swift',
    'm',
    'h',
    'mm',
    'c',
    'cc',
    'cpp',
    'cxx',
    'hpp',
    'hh',
    'plist',
    'pbxproj',
    'xcworkspacedata',
    'xcscheme',
    'storyboard',
    'xib',
    'properties',
    'cmake',
    'css',
    'js',
    'mjs',
    'cjs',
    'ts',
    'tsx',
    'jsx',
    'vue',
    'svelte',
    'scss',
    'sass',
    'less',
    'svg',
    'sh',
    'bash',
    'zsh',
    'fish',
    'bat',
    'cmd',
    'ps1',
    'py',
    'pyi',
    'rb',
    'go',
    'rs',
    'php',
    'lua',
    'r',
    'sql',
    'toml',
    'cfg',
    'ini',
    'conf',
    'env',
    'graphql',
    'gql',
    'proto',
    'gitignore',
    'dockerignore',
    'editorconfig',
    'npmrc',
    'metadata',
  };

  /// ツリー先頭に寄せるファイル名（ルート／各ディレクトリ内）。
  static const highPriorityFileNames = <String>{
    'pubspec.yaml',
    'analysis_options.yaml',
    'Package.swift',
    'README.md',
    'Info.plist',
    'pyproject.toml',
    'requirements.txt',
    'setup.py',
    'setup.cfg',
    'Pipfile',
    'package.json',
    'package-lock.json',
    'pnpm-lock.yaml',
    'yarn.lock',
    'tsconfig.json',
    'vite.config.ts',
    'vite.config.js',
    'next.config.js',
    'next.config.mjs',
    'next.config.ts',
    'index.html',
    'settings.gradle',
    'settings.gradle.kts',
    'build.gradle',
    'build.gradle.kts',
    'gradle.properties',
    'platformio.ini',
    'AndroidManifest.xml',
    'proguard-rules.pro',
  };

  /// ツリー先頭に寄せるディレクトリ名。
  static const highPriorityDirNames = <String>{
    ...agentConfigDirNames,
    'lib',
    'test',
    'tests',
    'Sources',
    'App',
    'Tests',
    'src',
    'include',
    'app',
    'pages',
    'components',
    'public',
    'java',
    'kotlin',
    'res',
  };

  /// AI Agent／エディタ拡張が設定・ルール・スキルを置く隠しフォルダ。
  /// 除外名と重なっても必ず中身まで走査する（操作・編集対象）。
  static const agentConfigDirNames = <String>{
    '.continue',
    '.agent',
    '.agents',
    '.cursor',
    '.claude',
    '.codex',
    '.gemini',
    '.github',
    '.windsurf',
    '.cline',
    '.roo',
    '.kiro',
    '.copilot',
    '.aider',
    '.vscode',
    '.lmcode',
  };

  static bool isExcludedDirName(String name) {
    final n = name.trim();
    if (n.isEmpty) return true;
    if (agentConfigDirNames.contains(n)) return false;
    if (n.endsWith('.egg-info')) return true;
    // 隠しディレクトリも除外リスト以外は走査対象（.continue / .agent 等）。
    return excludedDirNames.contains(n);
  }

  /// 相対パス（`/` 区切り）でのディレクトリ除外。
  static bool isExcludedDir(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    if (normalized.isEmpty) return false;
    final name = p.basename(normalized);
    if (isExcludedDirName(name)) return true;
    if (excludedRelativeDirs.contains(normalized)) return true;
    for (final ex in excludedRelativeDirs) {
      if (normalized.endsWith('/$ex')) return true;
    }
    return false;
  }

  static bool isTextFile(String path) {
    final name = p.basename(path);
    if (excludedFileNames.contains(name)) return false;
    if (name == 'pubspec.yaml' ||
        name == 'analysis_options.yaml' ||
        name == 'Package.swift' ||
        name == 'Info.plist' ||
        name == 'pyproject.toml' ||
        name == 'requirements.txt' ||
        name == 'setup.py' ||
        name == 'setup.cfg' ||
        name == 'Pipfile' ||
        name == 'Pipfile.lock' ||
        name == 'poetry.lock' ||
        name == 'package.json' ||
        name == 'package-lock.json' ||
        name == 'pnpm-lock.yaml' ||
        name == 'yarn.lock' ||
        name == 'tsconfig.json' ||
        name == 'index.html' ||
        name == 'settings.gradle' ||
        name == 'settings.gradle.kts' ||
        name == 'build.gradle' ||
        name == 'build.gradle.kts' ||
        name == 'gradle.properties' ||
        name == 'AndroidManifest.xml' ||
        name == 'proguard-rules.pro' ||
        name == 'Dockerfile' ||
        name == 'Makefile' ||
        name == 'CMakeLists.txt' ||
        name.startsWith('vite.config.') ||
        name.startsWith('next.config.') ||
        name.startsWith('tsconfig.')) {
      return true;
    }
    final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    // ドットファイルでも既知のテキスト拡張子なら読む（.eslintrc.json / .env.local 等）
    if (name.startsWith('.')) {
      if (name == '.gitignore' ||
          name == '.editorconfig' ||
          name == '.dockerignore' ||
          name == '.npmrc' ||
          name == '.nvmrc' ||
          name == '.gitattributes' ||
          name == '.prettierrc' ||
          name == '.eslintrc' ||
          name == '.babelrc' ||
          name == '.env' ||
          name.startsWith('.env.')) {
        return true;
      }
      return ext.isNotEmpty && textExtensions.contains(ext);
    }
    // 拡張子なしは既知の名前のみ読み込み可。それ以外は拡張子を付ければ読み込み可になる。
    if (ext.isEmpty) return knownExtensionlessNames.contains(name);
    return textExtensions.contains(ext);
  }

  /// 拡張子がなくても読み込み可とするファイル名。
  static const knownExtensionlessNames = <String>{
    'Dockerfile',
    'Makefile',
    'LICENSE',
    'Gemfile',
    'Podfile',
    'Procfile',
    'Rakefile',
    'Jenkinsfile',
    'Vagrantfile',
    'Brewfile',
    'Fastfile',
    'Appfile',
    'Cartfile',
    'Pipfile',
  };

  static int _fileSortKey(String name) {
    if (highPriorityFileNames.contains(name)) return 0;
    final lower = name.toLowerCase();
    if (lower.endsWith('.dart') ||
        lower.endsWith('.swift') ||
        lower.endsWith('.py') ||
        lower.endsWith('.tsx') ||
        lower.endsWith('.jsx') ||
        lower.endsWith('.ts') ||
        lower.endsWith('.js') ||
        lower.endsWith('.kt') ||
        lower.endsWith('.java')) {
      return 1;
    }
    return 2;
  }

  static int _dirSortKey(String name) {
    if (highPriorityDirNames.contains(name)) return 0;
    return 1;
  }

  static Future<CodingWorkspaceIndex> scan(
    String rootPath, {
    int? listedFileLimit,
    int? treeLineLimit,
    CodingWorkspaceKind? forceKind,
  }) async {
    final fileCap = listedFileLimit ?? maxListedFiles;
    final treeCap = treeLineLimit ?? maxTreeLines;
    final root = Directory(rootPath);
    if (!await root.exists()) {
      throw StateError('フォルダが見つかりません: $rootPath');
    }
    final files = <String>[];
    final dirs = <String>[];
    final unreadable = <String>[];
    final skippedDirs = <String>[];
    final treeLines = <String>[];
    var truncated = false;

    bool atCap() => files.length + unreadable.length >= fileCap;

    Future<void> walk(Directory dir, String rel, int depth) async {
      if (atCap()) {
        truncated = true;
        return;
      }
      List<FileSystemEntity> kids;
      try {
        kids = await dir.list(followLinks: false).toList();
      } catch (_) {
        return;
      }
      // 先にファイル・後でディレクトリ（深い document/ 等で tree が埋まり
      // ルートの README.md / pubspec.yaml が要約から消えるのを防ぐ）
      final fileKids = <File>[];
      final dirKids = <Directory>[];
      for (final entity in kids) {
        if (entity is File) {
          fileKids.add(entity);
        } else if (entity is Directory) {
          dirKids.add(entity);
        }
      }
      fileKids.sort((a, b) {
        final na = p.basename(a.path);
        final nb = p.basename(b.path);
        final byPri = _fileSortKey(na).compareTo(_fileSortKey(nb));
        if (byPri != 0) return byPri;
        return na.compareTo(nb);
      });
      dirKids.sort((a, b) {
        final na = p.basename(a.path);
        final nb = p.basename(b.path);
        final byPri = _dirSortKey(na).compareTo(_dirSortKey(nb));
        if (byPri != 0) return byPri;
        return na.compareTo(nb);
      });
      for (final entity in fileKids) {
        if (atCap()) {
          truncated = true;
          return;
        }
        final name = p.basename(entity.path);
        final childRel = (rel.isEmpty ? name : p.join(rel, name)).replaceAll(
          '\\',
          '/',
        );
        if (!isTextFile(entity.path)) {
          // 表示のみ（読み込み不可）。LLM 向け索引・ツリー要約には載せない。
          unreadable.add(childRel);
          continue;
        }
        files.add(childRel);
        if (treeLines.length < treeCap) {
          treeLines.add('${'  ' * depth}$name');
        }
      }
      for (final entity in dirKids) {
        if (atCap()) {
          truncated = true;
          return;
        }
        final name = p.basename(entity.path);
        final childRel = (rel.isEmpty ? name : p.join(rel, name)).replaceAll(
          '\\',
          '/',
        );
        if (isExcludedDir(childRel)) {
          // 未保存退避はツリーに出さない。それ以外の除外フォルダは名前だけ出す。
          if (name != CodingUnsavedBackup.directoryName) {
            skippedDirs.add(childRel);
          }
          continue;
        }
        dirs.add(childRel);
        if (treeLines.length < treeCap) {
          treeLines.add('${'  ' * depth}$name/');
        }
        await walk(entity, childRel, depth + 1);
      }
    }

    await walk(root, '', 0);
    final label = p.basename(root.path);
    final tree = StringBuffer()
      ..writeln('$label/')
      ..writeAll(treeLines, '\n');
    if (truncated) {
      tree.writeln('\n…（ファイル数上限のため省略）');
    }
    // 「小説として開く」で書いた `.lmcode-novel` があれば種別を小説に固定。
    // （マーカーはドットファイルのため索引に載らないことがある）
    final CodingWorkspaceKind kind;
    if (forceKind != null) {
      kind = forceKind;
    } else {
      final marker = File(
        p.join(root.path, CodingWorkspaceKindDetect.novelMarkerFileName),
      );
      if (await marker.exists()) {
        kind = CodingWorkspaceKind.novel;
      } else {
        kind = CodingWorkspaceKindDetect.fromLists(
          relativeFiles: files,
          relativeDirectories: dirs,
        );
      }
    }
    return CodingWorkspaceIndex(
      rootPath: root.path,
      rootLabel: label,
      relativeFiles: files,
      relativeDirectories: dirs,
      relativeUnreadableFiles: unreadable,
      relativeSkippedDirectories: skippedDirs,
      treeText: tree.toString(),
      truncated: truncated,
      kind: kind,
    );
  }
}

final class CodingWorkspaceIndex {
  const CodingWorkspaceIndex({
    required this.rootPath,
    required this.rootLabel,
    required this.relativeFiles,
    this.relativeDirectories = const [],
    this.relativeUnreadableFiles = const [],
    this.relativeSkippedDirectories = const [],
    required this.treeText,
    required this.truncated,
    this.kind = CodingWorkspaceKind.generic,
  });

  final String rootPath;
  final String rootLabel;
  final List<String> relativeFiles;

  /// 空フォルダ表示用。除外済みディレクトリの相対パス一覧。
  final List<String> relativeDirectories;

  /// 読み込み不可ファイル（ホワイトリスト外・拡張子なし等）。フォルダ表示専用。
  final List<String> relativeUnreadableFiles;

  /// 除外対象だがフォルダ表示だけ行うディレクトリ（中身は未走査）。
  final List<String> relativeSkippedDirectories;
  final String treeText;
  final bool truncated;

  /// 走査結果から判定したプロファイル。
  final CodingWorkspaceKind kind;
}
