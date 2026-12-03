import 'package:equatable/equatable.dart';

import 'coding_screen_design.dart';

enum CodingScreenDesignCardStatus {
  /// 保存待ち（自動実行 OFF では人が押すまで）。
  pending,

  /// 保存中。
  saving,

  /// 保存済み。閉じるで除去する。
  saved,

  /// 保存できなかった。理由をカードに残す。
  error,
}

/// 画面設計の保存カード（S16 設計「罫線UI」§6.1）。
///
/// モデルは Patch を出していないので、Add／Update カードではなく専用カードにする。
final class CodingScreenDesignCard extends Equatable {
  const CodingScreenDesignCard({
    required this.id,
    required this.screenId,
    required this.screenName,
    required this.role,
    required this.isNew,
    required this.designFile,
    required this.fileContent,
    required this.draft,
    this.changes = const [],
    this.warnings = const [],
    this.listBroken = false,
    this.status = CodingScreenDesignCardStatus.pending,
    this.errorMessage,
    this.needsListRebuild = false,
    this.omitCard = false,
  });

  /// カード自身の ID。
  final String id;

  /// 画面ID（`S03`）。
  final String screenId;
  final String screenName;
  final String role;

  /// true は新規、false は更新。
  final bool isNew;

  /// 画面設計フォルダ内のファイル名（`S03_ホーム.md`）。
  final String designFile;

  /// 保存する画面ファイルの本文。
  final String fileContent;
  final CodingScreenDesignDraft draft;

  /// 画面一覧への反映内容（プレビュー）。
  final List<String> changes;

  /// 一覧へ入れなかった遷移などの警告。
  final List<String> warnings;

  /// 生成時点で、画面一覧の表が壊れていた。
  final bool listBroken;
  final CodingScreenDesignCardStatus status;
  final String? errorMessage;

  /// 保存時に、壊れた表の作り直しの確認が要る。
  final bool needsListRebuild;

  /// 自動保存が成功する案。確認カードは出さない。失敗して人に返すとき false。
  final bool omitCard;

  String get relativePath => '$codingScreenDesignDir/$designFile';

  String get kindLabel => isNew ? '新規' : '更新';

  bool get isFinished => status == CodingScreenDesignCardStatus.saved;

  CodingScreenDesignCard copyWith({
    CodingScreenDesignCardStatus? status,
    String? errorMessage,
    bool clearError = false,
    bool? needsListRebuild,
    List<String>? changes,
    List<String>? warnings,
    bool? omitCard,
  }) {
    return CodingScreenDesignCard(
      id: id,
      screenId: screenId,
      screenName: screenName,
      role: role,
      isNew: isNew,
      designFile: designFile,
      fileContent: fileContent,
      draft: draft,
      changes: changes ?? this.changes,
      warnings: warnings ?? this.warnings,
      listBroken: listBroken,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      needsListRebuild: needsListRebuild ?? this.needsListRebuild,
      omitCard: omitCard ?? this.omitCard,
    );
  }

  @override
  List<Object?> get props => [
    id,
    status,
    errorMessage,
    needsListRebuild,
    changes,
    warnings,
    omitCard,
  ];
}

/// 送信前の確認ダイアログ（確認A／質問B）の内容（S16 設計 §5.3）。
final class CodingScreenDesignQuestion extends Equatable {
  const CodingScreenDesignQuestion({
    required this.confirm,
    required this.candidates,
    required this.nextId,
    this.reason,
  });

  /// true は確認A（候補1件）、false は質問B。
  final bool confirm;

  /// 修正の候補。質問Bで一致が無いときは一覧すべて。
  final List<CodingScreenEntry> candidates;

  /// 新規にしたときの ID。上限を超えるときは null（新規を選べない）。
  final String? nextId;
  final String? reason;

  @override
  List<Object?> get props => [
    confirm,
    candidates.map((c) => c.id).join(','),
    nextId,
    reason,
  ];
}
