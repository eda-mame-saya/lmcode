import 'dart:convert';

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

/// フロー図の図形 5 種（基本設計 22 §2.1）。
enum CodingFlowShapeKind {
  terminal(
    id: 'terminal',
    label: '端子',
    defaultText: '開始',
    defaultSize: Size(140, 48),
  ),
  process(
    id: 'process',
    label: '処理',
    defaultText: '処理',
    defaultSize: Size(160, 64),
  ),
  decision(
    id: 'decision',
    label: '判断',
    defaultText: '条件？',
    defaultSize: Size(160, 96),
  ),
  io(
    id: 'io',
    label: '入出力',
    defaultText: '入出力',
    defaultSize: Size(160, 64),
  ),
  subroutine(
    id: 'subroutine',
    label: '定義済み処理',
    defaultText: 'サブルーチン',
    defaultSize: Size(160, 64),
  );

  const CodingFlowShapeKind({
    required this.id,
    required this.label,
    required this.defaultText,
    required this.defaultSize,
  });

  final String id;
  final String label;
  final String defaultText;
  final Size defaultSize;

  static const Size minSize = Size(60, 32);

  static const Map<String, Alignment> defaultPorts = <String, Alignment>{
    'top': Alignment.topCenter,
    'right': Alignment.centerRight,
    'bottom': Alignment.bottomCenter,
    'left': Alignment.centerLeft,
  };

  static CodingFlowShapeKind fromId(String raw) {
    for (final kind in values) {
      if (kind.id == raw) return kind;
    }
    throw FormatException('未対応の図形種別です: $raw');
  }
}

/// フロー図の図形データ（基本設計 22 §3.2）。
@immutable
final class CodingFlowNodeData {
  const CodingFlowNodeData({
    required this.shape,
    this.text = '',
  });

  final CodingFlowShapeKind shape;
  final String text;

  CodingFlowNodeData copyWith({
    CodingFlowShapeKind? shape,
    String? text,
  }) {
    return CodingFlowNodeData(
      shape: shape ?? this.shape,
      text: text ?? this.text,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'shape': shape.id,
    'text': text,
  };

  factory CodingFlowNodeData.fromJson(Map<String, dynamic> json) {
    final rawShape = json['shape'];
    final rawText = json['text'];
    if (rawShape is! String) {
      throw const FormatException('図形の shape が文字列ではありません');
    }
    if (rawText is! String) {
      throw const FormatException('図形の text が文字列ではありません');
    }
    return CodingFlowNodeData(
      shape: CodingFlowShapeKind.fromId(rawShape),
      text: rawText,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CodingFlowNodeData &&
          other.shape == shape &&
          other.text == text;

  @override
  int get hashCode => Object.hash(shape, text);
}

/// フロー図の線データ（基本設計 22 §3.2）。
@immutable
final class CodingFlowLinkData {
  const CodingFlowLinkData({this.label = ''});

  final String label;

  CodingFlowLinkData copyWith({String? label}) {
    return CodingFlowLinkData(label: label ?? this.label);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (label.isNotEmpty) 'label': label,
  };

  factory CodingFlowLinkData.fromJson(Map<String, dynamic> json) {
    final raw = json['label'];
    if (raw == null) return const CodingFlowLinkData();
    if (raw is! String) {
      throw const FormatException('線の label が文字列ではありません');
    }
    return CodingFlowLinkData(label: raw);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CodingFlowLinkData && other.label == label;

  @override
  int get hashCode => label.hashCode;
}

/// `.lmflow` の読込結果。
@immutable
final class CodingFlowLoadResult {
  const CodingFlowLoadResult._({this.errorMessage});

  const CodingFlowLoadResult.ok() : this._();

  const CodingFlowLoadResult.error(String message)
    : this._(errorMessage: message);

  final String? errorMessage;

  bool get isOk => errorMessage == null;
}

typedef CodingFlowController =
    DiagramController<CodingFlowNodeData, CodingFlowLinkData>;

typedef CodingFlowEditing =
    DiagramEditing<CodingFlowNodeData, CodingFlowLinkData>;

/// フロー図（`.lmflow`）のパス判定・外枠読み書き・コントローラ生成（基本設計 22 §3／§4）。
abstract final class CodingFlowFile {
  static const String extension = '.lmflow';
  static const String formatName = 'lmcode-flow';
  static const int currentVersion = 1;
  static const int undoHistoryLimit = 100;

  /// Agent の `read_file` が `.lmflow` に対して返す固定メッセージ（基本設計 22 §4）。
  static const String agentUnsupportedMessage =
      'フロー図（.lmflow）は Agent では扱えません';

  /// 明暗両テーマで視認できる線の既定スタイル。
  static const LinkStyle defaultLinkStyle = LinkStyle(
    arrowType: ArrowType.pointedArrow,
    arrowSize: 6,
    lineWidth: 1.8,
    cornerRadius: 4,
    color: Color(0xff64748b),
  );

  static const JsonCodec<CodingFlowNodeData> nodeDataCodec =
      JsonCodec<CodingFlowNodeData>(
        encode: _encodeNodeData,
        decode: CodingFlowNodeData.fromJson,
      );

  static const JsonCodec<CodingFlowLinkData> linkDataCodec =
      JsonCodec<CodingFlowLinkData>(
        encode: _encodeLinkData,
        decode: CodingFlowLinkData.fromJson,
      );

  static Map<String, dynamic> _encodeNodeData(CodingFlowNodeData value) =>
      value.toJson();

  static Map<String, dynamic> _encodeLinkData(CodingFlowLinkData value) =>
      value.toJson();

  /// パスがフロー図（`.lmflow`）か。
  static bool isFlowPath(String? path) {
    if (path == null) return false;
    final normalized = path.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return false;
    return p.extension(normalized).toLowerCase() == extension;
  }

  /// 入力された名前（または相対パス）の末尾に `.lmflow` を補う。
  /// 既に `.lmflow`（大小無視）が付いていれば重ねず `.lmflow` に揃える。
  static String ensureExtension(String raw) {
    final trimmed = raw.replaceAll('\\', '/').trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.endsWith('/')) return '';
    final lower = trimmed.toLowerCase();
    if (lower.endsWith(extension)) {
      final stem = trimmed.substring(0, trimmed.length - extension.length);
      if (stem.isEmpty || stem.endsWith('/')) return '';
      return '$stem$extension';
    }
    return '$trimmed$extension';
  }

  /// 自己接続のみ不可（基本設計 22 §2.2）。
  static bool canConnect(
    ComponentData<CodingFlowNodeData> source,
    String? sourcePort,
    ComponentData<CodingFlowNodeData> target,
    String? targetPort,
  ) {
    return source.id != target.id;
  }

  /// フロー図用の [DiagramController] を生成する。
  static CodingFlowController createController({
    CanvasConfig canvasConfig = const CanvasConfig(),
  }) {
    return DiagramController<CodingFlowNodeData, CodingFlowLinkData>(
      canvasConfig: canvasConfig,
      componentDataCodec: nodeDataCodec,
      linkDataCodec: linkDataCodec,
      connectionValidator: canConnect,
    );
  }

  /// 空の `.lmflow` 本文を返す。
  static String emptyContent() {
    final controller = createController();
    try {
      return encode(controller);
    } finally {
      controller.dispose();
    }
  }

  /// [controller] の内容を `.lmflow` 外枠付き整形 JSON に変換する。
  static String encode(CodingFlowController controller) {
    final diagramMap =
        jsonDecode(controller.serialize()) as Map<String, dynamic>;
    final envelope = <String, dynamic>{
      'format': formatName,
      'version': currentVersion,
      'diagram': diagramMap,
    };
    return '${const JsonEncoder.withIndent('  ').convert(envelope)}\n';
  }

  /// `.lmflow` 本文を検証して [controller] に読み込む。
  ///
  /// 空文字列は空の図として扱う（基本設計 22 §3.3）。
  /// 壊れた本文では [controller] を変更せずエラーを返す。
  static CodingFlowLoadResult loadIntoController(
    String content,
    CodingFlowController controller,
  ) {
    if (content.trim().isEmpty) {
      controller.removeAllComponents();
      return const CodingFlowLoadResult.ok();
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (e) {
      return CodingFlowLoadResult.error('JSON として読み取れません: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      return const CodingFlowLoadResult.error(
        'ルート要素が JSON オブジェクトではありません',
      );
    }
    final format = decoded['format'];
    if (format != formatName) {
      return CodingFlowLoadResult.error(
        'フロー図の形式（format）が一致しません: ${format ?? '未指定'}',
      );
    }
    final version = decoded['version'];
    if (version is! int) {
      return CodingFlowLoadResult.error(
        'バージョン（version）が整数ではありません: ${version ?? '未指定'}',
      );
    }
    if (version > currentVersion) {
      return CodingFlowLoadResult.error(
        '未対応の新しいバージョンです（version: $version）',
      );
    }
    if (version != currentVersion) {
      return CodingFlowLoadResult.error(
        '未対応のバージョンです（version: $version）',
      );
    }
    final diagram = decoded['diagram'];
    if (diagram is! Map<String, dynamic>) {
      return const CodingFlowLoadResult.error('diagram データが見つかりません');
    }
    // 各コンポーネントに data（shape/text）が入っていることを先に確認する
    final components = diagram['components'];
    if (components is List) {
      for (var i = 0; i < components.length; i++) {
        final item = components[i];
        if (item is! Map<String, dynamic> || item['dynamic_data'] == null) {
          return CodingFlowLoadResult.error(
            '図形データ（components[$i]）が不足しています',
          );
        }
      }
    }
    try {
      controller.deserialize(
        jsonEncode(diagram),
        mode: DiagramImportMode.replace,
        validateConnections: true,
      );
    } on FormatException catch (e) {
      return CodingFlowLoadResult.error('図データの検証に失敗しました: ${e.message}');
    } on Object catch (e) {
      return CodingFlowLoadResult.error('図データを読み込めません: $e');
    }
    return const CodingFlowLoadResult.ok();
  }
}
