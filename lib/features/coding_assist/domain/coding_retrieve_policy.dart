import 'coding_pattern.dart';

/// パターンの `web_mode`／`rag_depth` とユーザー設定から、参照の可否を決める。
///
/// 正本: 09／11／14 DR-14。ユーザー設定は天井をさらに絞るだけ（広げない）。
/// 例外: 失敗駆動（A2）の事例検索は、パターンが fail_only／docs／docs+community のとき
/// 失敗ターンで自動的に許可する（13 X07「docs＝Docs＋失敗駆動」）。
final class CodingRetrieveCapabilities {
  const CodingRetrieveCapabilities({
    required this.docs,
    required this.community,
    required this.fetchUrl,
    required this.failDrivenWeb,
    required this.failDrivenActive,
    required this.localWorkspace,
    required this.localMemos,
    required this.localDeep,
    required this.allowOutboundErrorLogs,
  });

  /// `fetch_library_docs` を通常ターンで使える。
  final bool docs;

  /// 許可リスト型のコミュニティ検索（W1／A2）。
  final bool community;

  /// ユーザー提示 URL の `fetch_url`（15。検索 API なし）。
  final bool fetchUrl;

  /// パターンが失敗駆動 Web を許容するか（web_mode ≠ off）。
  final bool failDrivenWeb;

  /// いま検証失敗の再修正ターンで、失敗駆動が実効中か。
  final bool failDrivenActive;

  /// WS 内 md／README の索引＋ retrieve（R2）。
  final bool localWorkspace;

  /// 上流メモの保存・参照（R3）。標準以上。
  final bool localMemos;

  /// エラーログ整理を厚め／上流メモを厚め（深掘り）。
  final bool localDeep;

  /// 正規化後のエラー要約を外に出してよいか（R4。既定は不可）。
  /// 失敗駆動アクティブ時は正規化クエリの送信を別途許可する（[failDrivenActive]）。
  final bool allowOutboundErrorLogs;

  /// 正規化済みエラー由来の検索語を外に出してよいか。
  bool get allowsNormalizedErrorSearch =>
      allowOutboundErrorLogs || failDrivenActive;

  /// [webMode] とユーザー設定から能力を合成する。
  ///
  /// [forceDocs]: 「最新の情報を取得して調査」など、ユーザーが明示したとき。
  /// [forceFetchUrl]: 「URL を読んで調査」またはメッセージ内に URL があるとき。
  /// [failContext]: 検証失敗の再修正ターン。
  static CodingRetrieveCapabilities resolve({
    required CodingWebMode webMode,
    required CodingRagDepth ragDepth,
    required bool userDocsEnabled,
    required bool userCommunityEnabled,
    required bool userUrlFetchEnabled,
    required bool allowOutboundErrorLogs,
    bool forceDocs = false,
    bool forceFetchUrl = false,
    bool failContext = false,
  }) {
    final docs =
        userDocsEnabled &&
        switch (webMode) {
          CodingWebMode.off => false,
          CodingWebMode.onDemand => true,
          CodingWebMode.failOnly => failContext || forceDocs,
          CodingWebMode.docs || CodingWebMode.docsCommunity => true,
        };

    // 通常ターンのコミュニティは docs+community かつユーザー ON。
    // 失敗ターンは fail_only／docs／docs+community で A2 を自動許可（ユーザー ON 不要）。
    final community = switch (webMode) {
      CodingWebMode.docsCommunity => userCommunityEnabled || failContext,
      CodingWebMode.failOnly || CodingWebMode.docs => failContext,
      _ => false,
    };

    // URL 取得: off 以外。必要時／失敗時のみは明示（＋または URL 貼付）のとき。
    final fetchUrl =
        userUrlFetchEnabled &&
        switch (webMode) {
          CodingWebMode.off => false,
          CodingWebMode.onDemand || CodingWebMode.failOnly => forceFetchUrl,
          CodingWebMode.docs || CodingWebMode.docsCommunity => true,
        };

    final failDriven = switch (webMode) {
      CodingWebMode.off => false,
      CodingWebMode.onDemand => false,
      CodingWebMode.failOnly ||
      CodingWebMode.docs ||
      CodingWebMode.docsCommunity => true,
    };
    final failDrivenActive = failContext && failDriven;

    final localWorkspace = switch (ragDepth) {
      CodingRagDepth.recent => false,
      CodingRagDepth.keyword ||
      CodingRagDepth.workspace ||
      CodingRagDepth.deep => true,
    };
    final localMemos = switch (ragDepth) {
      CodingRagDepth.recent || CodingRagDepth.keyword => false,
      CodingRagDepth.workspace || CodingRagDepth.deep => true,
    };
    final localDeep = ragDepth == CodingRagDepth.deep;

    return CodingRetrieveCapabilities(
      docs: docs,
      community: community,
      fetchUrl: fetchUrl,
      failDrivenWeb: failDriven,
      failDrivenActive: failDrivenActive,
      localWorkspace: localWorkspace,
      localMemos: localMemos,
      localDeep: localDeep,
      allowOutboundErrorLogs: allowOutboundErrorLogs,
    );
  }
}

/// UI／プロンプト用の短いラベル。
extension CodingWebModeLabel on CodingWebMode {
  String get label => switch (this) {
    CodingWebMode.off => 'オフ',
    CodingWebMode.onDemand => '必要時',
    CodingWebMode.failOnly => '失敗時のみ',
    CodingWebMode.docs => 'Docs',
    CodingWebMode.docsCommunity => 'Docs＋コミュニティ',
  };
}

extension CodingRagDepthLabel on CodingRagDepth {
  String get label => switch (this) {
    CodingRagDepth.recent => '直近のみ',
    CodingRagDepth.keyword => 'キーワード',
    CodingRagDepth.workspace => 'WS 索引＋メモ',
    CodingRagDepth.deep => 'ログ／上流メモ厚め',
  };
}
