import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../api_settings/domain/entities/coding_llm_backend.dart';
import '../../../api_settings/domain/entities/local_llm_connection_settings.dart';
import '../../../api_settings/domain/entities/strata_connection_settings.dart';
import '../../../api_settings/domain/usecases/get_connection_settings.dart';
import '../../../api_settings/domain/usecases/save_connection_settings.dart';
import '../../../generative_ai/data/coding_llm_sidecar_coordinator.dart';
import '../../../generative_ai/data/coding_llm_sidecar_session.dart';
import '../../../generative_ai/data/local_llm_client.dart';
import '../../../generative_ai/data/local_llm_server_launcher.dart';
import '../../../generative_ai/data/strata_server_launcher.dart';
import '../../../generative_ai/domain/ai_generation_progress.dart';
import '../../data/coding_community_search_fetcher.dart';
import '../../data/coding_flutter_verify_runner.dart';
import '../../data/coding_xcode_membership_io.dart';
import '../../data/coding_xcode_selection_store.dart';
import '../../data/sourcekit_toolchain.dart';
import '../../data/swift_build_server.dart';
import '../../data/coding_library_docs_fetcher.dart';
import '../../data/coding_local_rag_store.dart';
import '../../data/coding_registry_api_checker.dart';
import '../../data/coding_url_fetcher.dart';
import '../../data/coding_screen_design_store.dart';
import '../../data/coding_system_sleeper.dart';
import '../../data/flutter_sdk_resolver.dart';
import '../../domain/coding_add_file_conflict.dart';
import '../../domain/coding_agent_tools.dart';
import '../../domain/coding_image_prompt.dart';
import '../../domain/coding_auto_loop.dart';
import '../../domain/coding_community_search.dart';
import '../../domain/coding_error_log_organize.dart';
import '../../domain/coding_fail_driven_web.dart';
import '../../domain/coding_failure_memory.dart';
import '../../domain/coding_generation_repeat.dart';
import '../../domain/coding_inline_diff.dart';
import '../../domain/coding_local_rag.dart';
import '../../domain/coding_registry_api.dart';
import '../../domain/coding_screen_design.dart';
import '../../domain/coding_screen_design_card.dart';
import '../../domain/coding_tool_loop_guard.dart';
import '../../domain/coding_auto_sleep.dart';
import '../../domain/coding_api_context_builder.dart';
import '../../domain/coding_context_estimator.dart';
import '../../domain/coding_fence_parser.dart';
import '../../domain/coding_flow_file.dart';
import '../../domain/coding_flutter_verify_policy.dart';
import '../../domain/coding_git.dart';
import '../../domain/coding_harness_settings.dart';
import '../../data/datasources/coding_ui_settings_local_datasource.dart';
import '../../domain/coding_agent_progress.dart';
import '../../domain/coding_pattern.dart';
import '../../domain/coding_retrieve_policy.dart';
import '../../domain/coding_url_fetch.dart';
import '../../domain/coding_patch.dart';
import '../../domain/coding_verify_next_steps.dart';
import '../../domain/coding_path_resolver.dart';
import '../../domain/coding_prompt_action.dart';
import '../../domain/coding_pubspec_package_change.dart';
import '../../domain/coding_swift_launch.dart';
import '../../domain/coding_symbol_index.dart';
import '../../domain/coding_task_evaluation.dart';
import '../../domain/coding_editor_file_kind.dart';
import '../../domain/coding_file_tree.dart';
import '../../domain/coding_text_file.dart';
import '../../domain/coding_unsaved_backup.dart';
import '../../domain/coding_untitled_file.dart';
import '../../domain/coding_folder_expansion.dart';
import '../../domain/coding_user_history_view.dart';
import '../../domain/coding_agent_map.dart';
import '../../domain/coding_novel_agent_rules.dart';
import '../../domain/coding_novel_keywords.dart';
import '../../domain/coding_workspace_kind.dart';
import '../../domain/coding_workspace_scan.dart';
import '../../domain/coding_workspace_session.dart';
import '../../domain/entities/coding_assist_entities.dart';
import '../../domain/repositories/coding_assist_repository.dart';
import '../../../log_investigate/data/log_investigate_store.dart';
import '../../../log_investigate/domain/log_investigate_models.dart';
import '../../../log_investigate/domain/log_investigate_tools.dart';
import '../prompt/coding_assist_prompts.dart';
import 'coding_assist_event.dart';
import 'coding_assist_state.dart';

export 'coding_assist_event.dart';
export 'coding_assist_state.dart';

class CodingAssistBloc extends Bloc<CodingAssistEvent, CodingAssistState> {
  CodingAssistBloc({
    required CodingAssistRepository repository,
    required GetConnectionSettings getConnectionSettings,
    required SaveConnectionSettings saveConnectionSettings,
    required LocalLlmClient localLlmClient,
    required LocalLlmServerLauncher localLlmServerLauncher,
    required StrataServerLauncher strataServerLauncher,
    required CodingLlmSidecarCoordinator sidecarCoordinator,
    required CodingLlmSidecarSession sidecarSession,
    required CodingUiSettingsLocalDataSource uiSettingsLocalDataSource,
  }) : _repository = repository,
       _getConnectionSettings = getConnectionSettings,
       _saveConnectionSettings = saveConnectionSettings,
       _localLlmClient = localLlmClient,
       _localLlmServerLauncher = localLlmServerLauncher,
       _strataServerLauncher = strataServerLauncher,
       _sidecarCoordinator = sidecarCoordinator,
       _sidecarSession = sidecarSession,
       _uiSettingsLocalDataSource = uiSettingsLocalDataSource,
       super(const CodingAssistState()) {
    on<CodingAssistStarted>(_onStarted);
    on<CodingAssistOpenWorkspaceRequested>(_onOpenWorkspace);
    on<CodingAssistOpenWorkspaceSetRequested>(_onOpenWorkspaceSet);
    on<CodingAssistAddWorkspaceFolderRequested>(_onAddWorkspaceFolder);
    on<CodingAssistRemoveWorkspaceFolderRequested>(_onRemoveWorkspaceFolder);
    on<CodingAssistOpenFileRequested>(_onOpenFile);
    on<CodingAssistDroppedFilesRequested>(_onDroppedFiles);
    on<CodingAssistRevealLineConsumed>(_onRevealLineConsumed);
    on<CodingAssistRevealInTreeRequested>(_onRevealInTree);
    on<CodingAssistRevealInTreeConsumed>(_onRevealInTreeConsumed);
    on<CodingAssistCloseTabRequested>(_onCloseTab);
    on<CodingAssistSelectTabRequested>(_onSelectTab);
    on<CodingAssistTabContentChanged>(_onTabContentChanged);
    on<CodingAssistSaveTabRequested>(_onSaveTab);
    on<CodingAssistUnsavedBackupTick>(_onUnsavedBackupTick);
    on<CodingAssistDiscardUnsavedBackupsRequested>(_onDiscardUnsavedBackups);
    on<CodingAssistDraftChanged>(_onDraftChanged);
    on<CodingAssistSendRequested>(_onSend);
    on<CodingAssistScreenDesignAnswered>(_onScreenDesignAnswered);
    on<CodingAssistScreenDesignSaveRequested>(_onScreenDesignSave);
    on<CodingAssistScreenDesignDismissed>(_onScreenDesignDismissed);
    on<CodingAssistTaskEvaluateRequested>(_onTaskEvaluate);
    on<CodingAssistStopRequested>(_onStop);
    on<CodingAssistApplyPatchRequested>(_onApplyPatch);
    on<CodingAssistApproveCreateFileRequested>(_onApproveCreateFile);
    on<CodingAssistRejectPatchRequested>(_onRejectPatch);
    on<CodingAssistMarkPatchAppliedRequested>(_onMarkPatchApplied);
    on<CodingAssistKeepStagedPatchRequested>(_onKeepStagedPatch);
    on<CodingAssistUndoStagedPatchRequested>(_onUndoStagedPatch);
    on<CodingAssistKeepStagedHunkRequested>(
      (event, emit) => _onResolveStagedHunk(
        event.patchId,
        event.hunkIndex,
        keep: true,
        emit: emit,
      ),
    );
    on<CodingAssistUndoStagedHunkRequested>(
      (event, emit) => _onResolveStagedHunk(
        event.patchId,
        event.hunkIndex,
        keep: false,
        emit: emit,
      ),
    );
    on<CodingAssistReproposePatchRequested>(_onReproposePatch);
    on<CodingAssistAddFileConflictChoiceRequested>(_onAddFileConflictChoice);
    on<CodingAssistNewThreadRequested>(_onNewThread);
    on<CodingAssistHistoryOpenRequested>(_onHistoryOpen);
    on<CodingAssistHistoryCloseRequested>(_onHistoryClose);
    on<CodingAssistOpenThreadRequested>(_onOpenThread);
    on<CodingAssistDeleteThreadRequested>(_onDeleteThread);
    on<CodingAssistSelectionAttached>(_onSelectionAttached);
    on<CodingAssistSelectionCleared>(_onSelectionCleared);
    on<CodingAssistFolderFilesAttachRequested>(_onFolderFilesAttachRequested);
    on<CodingAssistFolderStructureAttached>(_onFolderStructureAttached);
    on<CodingAssistFolderStructureRemoved>(_onFolderStructureRemoved);
    on<CodingAssistImagesAttached>(_onImagesAttached);
    on<CodingAssistImageRemoved>(_onImageRemoved);
    on<CodingAssistOpenFilesAttached>(_onOpenFilesAttached);
    on<CodingAssistOpenFileAttachmentRemoved>(_onOpenFileAttachmentRemoved);
    on<CodingAssistOpenFileAttachmentsCleared>(_onOpenFileAttachmentsCleared);
    on<CodingAssistProgramAnalyzeRequested>(_onProgramAnalyze);
    on<CodingAssistEditLastUserRequested>(_onEditLastUser);
    on<CodingAssistRerunLastUserRequested>(_onRerunLastUser);
    on<CodingAssistRevokeLastTurnRequested>(_onRevokeLastTurn);
    on<CodingAssistCodingModelChanged>(_onCodingModelChanged);
    on<CodingAssistLlmStartRequested>(_onLlmStartRequested);
    on<CodingAssistLlmStopRequested>(_onLlmStopRequested);
    on<CodingAssistCodingThinkingChanged>(_onCodingThinkingChanged);
    on<CodingAssistStrataThinkingEffortChanged>(_onStrataThinkingEffortChanged);
    on<CodingAssistAgentAutoRunChanged>(_onAgentAutoRunChanged);
    on<CodingAssistAgentAutoAllowReadFileChanged>(
      _onAgentAutoAllowReadFileChanged,
    );
    on<CodingAssistWebLibraryDocsChanged>(_onWebLibraryDocsChanged);
    on<CodingAssistWebCommunitySearchChanged>(_onWebCommunitySearchChanged);
    on<CodingAssistWebUrlFetchChanged>(_onWebUrlFetchChanged);
    on<CodingAssistOutboundErrorLogsChanged>(_onOutboundErrorLogsChanged);
    on<CodingAssistUiFontSizesChanged>(_onUiFontSizesChanged);
    on<CodingAssistHarnessChanged>(_onHarnessChanged);
    on<CodingAssistPatternChanged>(_onPatternChanged);
    on<CodingAssistAutoSleepSettingsChanged>(_onAutoSleepSettingsChanged);
    on<CodingAssistAutoSleepCancelled>(_onAutoSleepCancelled);
    on<CodingAssistAutoSleepDeadlineReached>(_onAutoSleepDeadlineReached);
    on<CodingAssistIndentSizeChanged>(_onIndentSizeChanged);
    on<CodingAssistNovelSettingsChanged>(_onNovelSettingsChanged);
    on<CodingAssistNovelKeywordsReloadRequested>(_onNovelKeywordsReload);
    on<CodingAssistPromptFavoriteToggled>(_onPromptFavoriteToggled);
    on<CodingAssistPromptActionToggled>(_onPromptActionToggled);
    on<CodingAssistCompactContextRequested>(_onCompactContext);
    on<CodingAssistErrorConsumed>(_onErrorConsumed);
    on<CodingAssistRefreshWorkspaceRequested>(_onRefreshWorkspace);
    on<CodingAssistGenerateAgentMapRequested>(_onGenerateAgentMap);
    on<CodingAssistReloadActiveTabFromDiskRequested>(
      _onReloadActiveTabFromDisk,
    );
    on<CodingAssistCreateFileRequested>(_onCreateFile);
    on<CodingAssistCreateFlowFileRequested>(_onCreateFlowFile);
    on<CodingAssistCreateUntitledFileRequested>(_onCreateUntitledFile);
    on<CodingAssistCreateFolderRequested>(_onCreateFolder);
    on<CodingAssistMovePathRequested>(_onMovePath);
    on<CodingAssistRenamePathRequested>(_onRenamePath);
    on<CodingAssistDeletePathRequested>(_onDeletePath);
    on<CodingAssistGitAddRequested>(_onGitAdd);
    on<CodingAssistAppendDraftRequested>(_onAppendDraft);
    on<CodingAssistSyncTabContentsRequested>(_onSyncTabContents);
    on<CodingAssistRemoveRecentWorkspaceRequested>(_onRemoveRecentWorkspace);
    on<CodingAssistFolderExpansionCaptured>(_onFolderExpansionCaptured);
    on<CodingAssistAgentPaneModeChanged>(_onAgentPaneModeChanged);
    on<CodingAssistLogPackImportRequested>(_onLogPackImport);
    on<CodingAssistLogPackSelected>(_onLogPackSelected);
    on<CodingAssistLogSavedQueryRunRequested>(_onLogSavedQueryRun);
    on<CodingAssistLogSavedQuerySaveRequested>(_onLogSavedQuerySave);
  }

  final CodingAssistRepository _repository;
  final LogInvestigateStore _logStore = LogInvestigateStore();

  /// モード切替時に退避するコーディング／ログ会話。
  CodingThread? _parkedCodingThread;
  String _parkedCodingDraft = '';
  CodingThread? _parkedLogThread;
  String _parkedLogDraft = '';

  static const _logInvestigateWorkspaceKey = '__log_investigate__';
  final GetConnectionSettings _getConnectionSettings;
  final SaveConnectionSettings _saveConnectionSettings;
  final LocalLlmClient _localLlmClient;
  final LocalLlmServerLauncher _localLlmServerLauncher;
  final StrataServerLauncher _strataServerLauncher;
  final CodingLlmSidecarCoordinator _sidecarCoordinator;
  final CodingLlmSidecarSession _sidecarSession;
  final CodingUiSettingsLocalDataSource _uiSettingsLocalDataSource;

  bool _cancelRequested = false;

  /// 起動処理の世代。設定画面から戻って再入場したとき、古い待ちの結果で上書きしない。
  int _sidecarEpoch = 0;

  /// このターンで、自動実行の不足パスをアプリがすでに開いたか。
  bool _autoSuppliedNamedPaths = false;

  /// 自動実行の入れ子（検証の修正ターンなど）を含む深さ。0 が周期の外。
  int _autoCycleDepth = 0;
  bool _autoSleepArmed = false;
  bool _autoSleepDeadlineReached = false;
  bool _autoSleepInProgress = false;
  DateTime? _autoSleepStartedAt;
  Timer? _autoSleepTimer;
  Timer? _unsavedBackupTimer;

  /// 戻るときの破棄のあと、close で退避を書き直さない。
  bool _suppressUnsavedBackup = false;

  /// 生成ハンドラの完了を待たずにアイコンと停止ボタンへ反映する。
  final ValueNotifier<bool> autoSleepArmedNow = ValueNotifier(false);

  /// 開いている未保存タブの退避を消してから画面を閉じる。
  Future<void> discardUnsavedBackups() {
    if (isClosed) return Future.value();
    final done = Completer<void>();
    add(CodingAssistDiscardUnsavedBackupsRequested(done));
    return done.future;
  }

  @override
  Future<void> close() async {
    _autoSleepTimer?.cancel();
    _stopUnsavedBackupTimer();
    if (!_suppressUnsavedBackup) {
      try {
        await _writeUnsavedBackups();
      } catch (_) {}
    }
    autoSleepArmedNow.dispose();
    _logStore.closeAll();
    return super.close();
  }

  /// 自動実行中でも、スリープ予定だけをすぐ止める。Agent の生成は止めない。
  void cancelAutoSleepNow() {
    _autoSleepTimer?.cancel();
    _autoSleepTimer = null;
    _autoSleepDeadlineReached = false;
    _autoSleepStartedAt = null;
    _markAutoSleepArmed(false);
    if (!isClosed) add(const CodingAssistAutoSleepCancelled());
  }

  void _markAutoSleepArmed(bool armed) {
    _autoSleepArmed = armed;
    if (autoSleepArmedNow.value != armed) {
      autoSleepArmedNow.value = armed;
    }
  }

  /// 適用失敗→再提案の回数（パス単位。上限はハーネス）。
  final Map<String, int> _reproposedCounts = <String, int>{};

  /// 生成中に溜めた再提案対象（ターン終了後にまとめて実行）。
  final List<CodingProposedPatch> _queuedRepropose = <CodingProposedPatch>[];

  /// 手動適用モードで、カード出現時の事前チェックを済ませたパッチ ID。
  final Set<String> _prechecked = <String>{};

  /// 事前チェック NG で自動再提案したパス。1回だけにするため、人の送信まで保持。
  final Set<String> _precheckRetriedPaths = <String>{};

  /// 画面の言語サーバ。未起動なら null のまま（grep 等だけ）。
  CodingSymbolIndex? _symbolIndex;
  CodingSymbolIndex? get symbolIndex => _symbolIndex;
  set symbolIndex(CodingSymbolIndex? value) {
    _symbolIndex = value;
    value?.applyHarness(state.harness);
  }

  /// 送信直前に組み立てるシグネチャ地図。
  String _symbolMap = '';

  /// 再提案の理由（patchId → 種別）。
  final Map<String, _CodingReproposeKind> _reproposeKinds =
      <String, _CodingReproposeKind>{};

  /// 適用に失敗した理由（patchId → 理由）。再提案の指示に載せる。
  final Map<String, CodingPatchFailure> _reproposeFailures =
      <String, CodingPatchFailure>{};

  final CodingFlutterVerifyRunner _flutterVerify = CodingFlutterVerifyRunner();

  /// 人の送信以降に始めた修正セット数。自動検証の修正ターンではリセットしない。
  int _verifyFixSetsUsed = 0;

  /// いまの Agent ターンが検証失敗の再修正か（A2・failContext）。
  bool _agentTurnFailContext = false;

  /// この Agent 往復で URL 取得を強制／許可する（＋または依頼文の URL）。
  bool _agentTurnForceFetchUrl = false;

  /// 人の送信以降に自動で書けた Update／Add 件数。
  int _updatesAppliedThisCycle = 0;

  /// この周期でディスクへ書いた相対パス。次の自動実行では当初の添付を捨て、現状を読む。
  final Set<String> _writtenPathsThisCycle = <String>{};

  /// 直近の修正セットで自動で書けた Update／Add 件数。
  int _updatesAppliedThisSet = 0;

  /// ＋の「テストを実行」が付いた送信。書き込みが無くても検証する。
  bool _flutterVerifyRequested = false;

  /// 文書だけの＋。書き込み後の analyze／test を始めない。
  bool _documentOnlyTurn = false;

  /// 検証結果の報告ターン。ここから再検証へ戻さない。
  bool _flutterVerifyReportTurn = false;

  /// この周期で pubspec.yaml のパッケージ追加を人が行う必要がある。
  bool _packageInstallNeeded = false;

  /// 同一実行で新規会話へ移した回数。1回まで。人の送信で戻す。
  int _autoLoopRelocations = 0;

  /// 直前の Agent 回答。ツールだけの応答は入れない。
  CodingAutoExecution? _lastAutoAnswer;

  /// 直前の失敗した検証コマンド。
  CodingAutoExecution? _lastAutoCommand;

  /// この検証周期で本文を渡せたパス。セットをまたいで開き直さない。
  final Set<String> _verifyOpenedPaths = <String>{};

  /// この検証周期で開けなかったパス。セットをまたいで再要求しない。
  final Set<String> _verifyUnopenedPaths = <String>{};

  /// 今の Agent ターンで API にだけ載せる本文。ネストした再提案が終わったら戻す。
  List<({String path, String body})> _turnPreloadReads = const [];

  /// 生成中に繰り返しを見つけて切った。ユーザーの停止とは別。
  bool _repeatAbort = false;

  /// [_repeatAbort] のときの、切る手前までの本文。採用できるかも持つ。
  CodingStreamCut? _streamCut;

  /// 生成中の検査を済ませた本文の長さ。毎トークンでは調べない。
  int _streamCheckedLength = 0;

  /// 人の送信以降の失敗（同じ Patch の適用失敗、検証の失敗、既に出た回答）。
  final CodingFailureMemory _failureMemory = CodingFailureMemory();

  /// 直前の検証失敗以降にディスクへ書いた相対パス。次の修正依頼の履歴に載せる。
  final Set<String> _writtenPathsThisSet = <String>{};

  /// 1回の応答で実行するツール呼び出しの上限。
  ///
  /// 運用パターンの読取バッチに連動（軽快は短く）。読取バッチよりは小さくしない。
  int get _toolCallLimit => codingEffectiveToolCallLimit(
    readFilesPerBatch: state.harness.readFilesPerBatch,
  );

  /// フッターの段階表示。自動修正中は何セット目かも載せる（12 V4）。
  CodingAgentProgress _progress(CodingAgentPhase phase) => CodingAgentProgress(
    phase,
    fixSet: _verifyFixSetsUsed,
    fixMax: state.harness.maxVerifySets,
  );

  void _resetFlutterVerifyCycle() {
    _verifyFixSetsUsed = 0;
    _updatesAppliedThisCycle = 0;
    _updatesAppliedThisSet = 0;
    _writtenPathsThisCycle.clear();
    _verifyOpenedPaths.clear();
    _verifyUnopenedPaths.clear();
    _flutterVerifyRequested = false;
    _documentOnlyTurn = false;
    _packageInstallNeeded = false;
    _autoLoopRelocations = 0;
    _lastAutoAnswer = null;
    _lastAutoCommand = null;
    _failureMemory.clear();
    _writtenPathsThisSet.clear();
  }

  bool _generationCancelled() => _cancelRequested || _repeatAbort;

  void _resetStreamGuard() {
    _repeatAbort = false;
    _streamCut = null;
    _streamCheckedLength = 0;
  }

  /// 生成中の本文が暴走していたら、そこで生成を切る。
  ///
  /// 見るのは、同じツール呼び出しの繰り返し、ツール呼び出しの出しすぎ、
  /// 同じ行や段落の繰り返し。切る手前までの本文は [_streamCut] に残す。
  void _noteGenerationRepeat(AiGenerationProgress progress) {
    if (_repeatAbort || _cancelRequested) return;
    if (progress.phase != AiGenerationPhase.generating) return;
    final text = progress.partialText;
    if (text.isEmpty || text.startsWith('（思考中')) return;
    if (text.length < _streamCheckedLength) _streamCheckedLength = 0;
    if (text.length - _streamCheckedLength < codingStreamCheckStride) return;
    _streamCheckedLength = text.length;
    final cut = codingStreamCut(text, toolCallLimit: _toolCallLimit);
    if (cut == null) return;
    _streamCut = cut;
    _repeatAbort = true;
  }

  /// 生成を切ったとき、または生成し終えた応答に繰り返しがあるときの扱い。
  ///
  /// 繰り返しの手前に実行できるツールか閉じた Patch があれば、そこまでを
  /// 応答として採用する。無ければ応答ごと破棄する。繰り返しが無ければ null。
  ({String reply, String note, String status})? _settleRunawayReply(
    String reply,
  ) {
    final cut =
        _streamCut ?? codingStreamCut(reply, toolCallLimit: _toolCallLimit);
    final aborted = _repeatAbort;
    _resetStreamGuard();
    if (cut == null) {
      if (!aborted) return null;
      return (
        reply: codingGenerationRepeatDiscarded,
        note: codingGenerationRepeatDiscarded,
        status: '同じ内容が続いたため切りました',
      );
    }
    if (cut.actionable) {
      return (
        reply: cut.kept,
        note: cut.traceNote,
        status: '${cut.reason}ため、手前までを採用しました',
      );
    }
    return (
      reply: codingGenerationRepeatDiscarded,
      note: '（${cut.reason}ため、この応答は破棄しました）',
      status: '${cut.reason}ため切りました',
    );
  }

  String _launchStatus(
    LocalLlmConnectionSettings llm,
    LocalLlmServerApplyResult launched,
  ) {
    return [
      'モデル: ${llm.resolvedCodingModelLabel}',
      if (launched.mtpDraftFileName != null) 'MTP ${launched.mtpDraftFileName}',
      if (launched.mmprojFileName != null) '画像 ${launched.mmprojFileName}',
    ].join(' / ');
  }

  List<Map<String, dynamic>> _withPreloadReads(
    List<Map<String, String>> messages,
  ) {
    final out = <Map<String, dynamic>>[
      for (final message in messages) Map<String, dynamic>.from(message),
    ];
    if (_turnPreloadReads.isEmpty) return out;
    out.add({
      'role': 'user',
      'content': codingSuppliedFileBodies(_turnPreloadReads),
    });
    return out;
  }

  /// このターンの添付画像を、最後の user として足す。テキストだけの送信はそのまま。
  List<Map<String, dynamic>> _apiMessagesWithImages(
    List<Map<String, dynamic>> messages,
    List<CodingChatMessage> thread,
  ) {
    if (!state.canAttachImages) return messages;
    final paths = codingLatestTurnImagePaths(thread);
    final content = codingImageUserContent(paths);
    if (content == null) return messages;
    return [
      ...messages,
      {'role': 'user', 'content': content},
    ];
  }

  void _armFlutterVerifyIfMarked(String text) {
    if (text.contains(codingAssistFlutterVerifyMarker)) {
      _flutterVerifyRequested = true;
    }
  }

  void _armDocumentOnlyTurn({
    required List<CodingPromptAction> actions,
    required String text,
  }) {
    _documentOnlyTurn =
        CodingPromptAction.skipsFlutterVerify(actions) ||
        (actions.isEmpty && codingTextSkipsFlutterVerify(text));
  }

  String _systemPromptFor(
    String? root, {
    CodingWorkspaceIndex? index,
    CodingHarnessSettings? harness,
    bool? failContext,
  }) {
    if (state.isLogInvestigateMode) {
      final packId = state.selectedLogPackId ?? '';
      final packName = state.logPackSummaries
          .where((p) => p.id == packId)
          .map((p) => p.name)
          .followedBy(const [''])
          .first;
      final buf = StringBuffer(logInvestigateSystemPromptBuiltIn.trim())
        ..writeln()
        ..writeln(logInvestigateToolPromptBuiltIn.trim());
      if (packId.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('現在の Pack: $packName ($packId)');
      } else {
        buf
          ..writeln()
          ..writeln('Pack 未選択。ユーザーに取り込み／選択を促す。');
      }
      return buf.toString();
    }
    final limits = harness ?? state.harness;
    final resolved = index ?? state.index;
    final kind = resolved?.kind ?? CodingWorkspaceKind.generic;
    final failures = limits.maxReadFailuresPerPath;
    final buf = StringBuffer(
      CodingWorkspaceKindDetect.systemPrompt(
        kind,
      ).replaceAll('3回', '$failures回'),
    );
    if (symbolIndex?.isReady == true) {
      buf
        ..writeln()
        ..writeln(CodingWorkspaceKindDetect.symbolToolsFor(kind).trim());
    }
    final caps = _retrieveCapabilities(
      forceDocs: state.appliedPromptActions.contains(
        CodingPromptAction.fetchLatestDocs,
      ),
      forceFetchUrl:
          _agentTurnForceFetchUrl ||
          state.appliedPromptActions.contains(
            CodingPromptAction.fetchUrlInvestigate,
          ) ||
          codingExtractHttpUrls(state.draft).isNotEmpty,
      failContext: failContext ?? _agentTurnFailContext,
    );
    if (caps.failDrivenActive) {
      buf
        ..writeln()
        ..writeln(
          '【失敗駆動】検証失敗の再修正。渡された事例検索の引用を優先し、'
          '足りなければ search_community／fetch_library_docs を使ってよい。'
          '検索に失敗してもローカル調査で続行する。',
        );
    }
    if (caps.docs) {
      buf
        ..writeln()
        ..writeln(CodingWorkspaceKindDetect.libraryDocsToolsFor().trim())
        ..writeln()
        ..writeln(codingRegistryApiToolPromptBuiltIn.trim());
    }
    if (caps.fetchUrl) {
      buf
        ..writeln()
        ..writeln(codingUrlFetchToolPromptBuiltIn.trim());
    }
    if (caps.community) {
      buf
        ..writeln()
        ..writeln(codingCommunitySearchToolPromptBuiltIn.trim());
    }
    // エラーログ整理は常に端末内で使える（外向きではない）。
    buf
      ..writeln()
      ..writeln(codingErrorLogOrganizeToolPromptBuiltIn.trim());
    if (caps.localWorkspace) {
      buf
        ..writeln()
        ..writeln(codingLocalRetrieveToolPromptBuiltIn.trim());
    }
    if (caps.localMemos) {
      buf
        ..writeln()
        ..writeln(codingUpstreamMemoToolPromptBuiltIn.trim());
    }
    if (root != null && root.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('プロファイル: ${CodingWorkspaceKindDetect.displayLabel(kind)}')
        ..writeln('ワークスペース: $root');
      final folders = state.workspaceFolders;
      if (folders.length > 1) {
        buf.writeln(
          'フォルダは複数ある。パスは「表示名/フォルダ内の相対パス」。'
          'ベースの配置規則は、ベースと同じ種別のフォルダに使う。'
          '別種のフォルダは list_dir で見た並びにする。',
        );
        for (var i = 0; i < folders.length; i++) {
          final folder = folders[i];
          final role = i == 0 ? 'ベース' : '追加';
          buf.writeln(
            '- ${folder.label}（${CodingWorkspaceKindDetect.displayLabel(folder.kind)}・$role） ${folder.rootPath}',
          );
        }
      }
      final treeHint = _treeHintForPrompt(resolved, limits.systemTreeChars);
      if (treeHint.isNotEmpty) {
        buf
          ..writeln('ファイル樹（要約）:')
          ..writeln(treeHint);
      }
      final mapSnippet = CodingAgentMapReader.readIndexSnippetSync(root);
      if (mapSnippet != null && mapSnippet.trim().isNotEmpty) {
        buf
          ..writeln('実装マップ:')
          ..writeln(mapSnippet.trim());
      }
      if (kind == CodingWorkspaceKind.novel) {
        final rulesSnippet = CodingNovelAgentRules.readIndexSnippetSync(root);
        if (rulesSnippet.trim().isNotEmpty) {
          buf
            ..writeln('小説の Agent ルール（.agent/rules/）:')
            ..writeln(rulesSnippet.trim());
        }
      }
      if (_symbolMap.isNotEmpty) {
        buf
          ..writeln('シンボル地図（開いているファイルと取り込み中のシグネチャ。本文なし）:')
          ..writeln(_symbolMap);
      }
    }
    return buf.toString();
  }

  String _treeHintForPrompt(CodingWorkspaceIndex? anchor, int maxChars) {
    final folders = state.workspaceFolders;
    if (folders.length <= 1) {
      final tree = anchor?.treeText ?? '';
      if (tree.length <= maxChars) return tree;
      return '${tree.substring(0, maxChars)}\n…';
    }
    final buf = StringBuffer();
    var remainChars = maxChars;
    var remainLines = state.harness.maxTreeLines;
    for (var i = 0; i < folders.length; i++) {
      if (remainChars <= 0 || remainLines <= 0) break;
      final folder = folders[i];
      final header =
          '【${folder.label}・${CodingWorkspaceKindDetect.displayLabel(folder.kind)}'
          '${i == 0 ? '・ベース' : ''}】\n';
      final body = _clipTreeLines(folder.index.treeText, remainLines);
      final piece = '$header$body\n';
      if (piece.length <= remainChars) {
        buf.write(piece);
        remainChars -= piece.length;
        remainLines -= _treeLineCount(body);
        continue;
      }
      if (i == 0) {
        final room = remainChars.clamp(0, piece.length);
        buf.write(piece.substring(0, room));
        buf.write('\n…');
      }
      break;
    }
    return buf.toString().trimRight();
  }

  static int _treeLineCount(String tree) {
    if (tree.isEmpty) return 0;
    final lines = tree.split('\n');
    if (lines.last.isEmpty) return lines.length - 1;
    return lines.length;
  }

  static String _clipTreeLines(String tree, int maxLines) {
    if (maxLines <= 0 || tree.isEmpty) return '';
    if (_treeLineCount(tree) <= maxLines) return tree;
    final lines = tree.split('\n');
    return '${lines.take(maxLines).join('\n')}\n…';
  }

  int _estimateUsedTokens({
    List<CodingChatMessage>? messages,
    String? draft,
    int? contextSize,
    String? workspaceRoot,
    CodingWorkspaceIndex? index,
    CodingAttachedSelection? attachedSelection,
    List<CodingAttachedOpenFile>? attachedOpenFiles,
    List<CodingAttachedFolderStructure>? attachedFolderStructures,
    bool clearAttached = false,
    bool clearAttachedOpenFiles = false,
    bool clearAttachedFolderStructures = false,
    CodingThread? thread,
    CodingHarnessSettings? harness,
    Set<String> restoreReadPaths = const {},
  }) {
    final limits = harness ?? state.harness;
    final th = thread ?? state.thread;
    final msgs = messages ?? th?.messages ?? state.messages;
    final input = draft ?? state.draft;
    final c = contextSize ?? state.contextSize;
    final autoExecute = state.localLlm.codingAutoApplyPatches;
    // 見積は API 送信ビュー基準（S16 §5.7。自動実行中は §5.7.6 の作業記憶）
    var history = 0;
    for (final body in CodingApiContextBuilder.apiContentBodies(
      msgs,
      compactedSummary: th?.compactedSummary,
      compactedUpToExclusive: th?.compactedUpToExclusive ?? 0,
      symbolTools: symbolIndex?.isReady == true,
      autoExecute: autoExecute,
      pendingPatchPaths: _pendingPatchPaths(th),
      harness: limits,
      restoreReadPaths: restoreReadPaths,
    )) {
      history +=
          CodingContextEstimator.estimateTokens(
            body,
            charsPerToken: limits.charsPerToken,
          ) +
          4;
    }
    final systemText = _systemPromptFor(
      workspaceRoot ?? state.workspaceRoot,
      index: index,
      harness: limits,
    );
    final system =
        CodingContextEstimator.estimateTokens(
          systemText,
          charsPerToken: limits.charsPerToken,
        ) +
        (systemText.isEmpty ? 0 : 4);
    final pending = CodingContextEstimator.estimateTokens(
      input,
      charsPerToken: limits.charsPerToken,
    );
    final attached = clearAttached
        ? null
        : (attachedSelection ?? state.attachedSelection);
    final attachedTokens = attached == null
        ? 0
        : CodingContextEstimator.estimateTokens(
            attached.toPromptBlock(),
            charsPerToken: limits.charsPerToken,
          );
    final openFiles = clearAttachedOpenFiles
        ? const <CodingAttachedOpenFile>[]
        : (attachedOpenFiles ?? state.attachedOpenFiles);
    var openFileTokens = 0;
    for (final f in openFiles) {
      openFileTokens += CodingContextEstimator.estimateTokens(
        f.toPromptBlock(maxChars: limits.openFileMaxChars),
        charsPerToken: limits.charsPerToken,
      );
    }
    final folders = clearAttachedFolderStructures
        ? const <CodingAttachedFolderStructure>[]
        : (attachedFolderStructures ?? state.attachedFolderStructures);
    var folderTokens = 0;
    for (final folder in folders) {
      folderTokens += CodingContextEstimator.estimateTokens(
        folder.toPromptBlock(),
        charsPerToken: limits.charsPerToken,
      );
    }
    final reserve = (c * limits.replyReserveRatio).ceil();
    return history +
        system +
        pending +
        attachedTokens +
        openFileTokens +
        folderTokens +
        reserve;
  }

  /// 検査・再指示の見積。作業記憶と添付の再加算はしない。
  int _estimateDeliverableTokens(
    List<Map<String, String>> apiMessages,
    String systemText,
  ) {
    final limits = state.harness;
    var used = 0;
    for (final message in apiMessages) {
      used +=
          CodingContextEstimator.estimateTokens(
            message['content'] ?? '',
            charsPerToken: limits.charsPerToken,
          ) +
          4;
    }
    used +=
        CodingContextEstimator.estimateTokens(
          systemText,
          charsPerToken: limits.charsPerToken,
        ) +
        (systemText.isEmpty ? 0 : 4);
    final context = state.contextSize;
    return used + (context * limits.replyReserveRatio).ceil();
  }

  String _composeUserTextWithAttachments(String draftText) {
    final parts = <String>[];
    for (final f in state.attachedOpenFiles) {
      parts.add(f.toPromptBlock(maxChars: state.harness.openFileMaxChars));
    }
    final sel = state.attachedSelection;
    if (sel != null) parts.add(sel.toPromptBlock());
    for (final folder in state.attachedFolderStructures) {
      final block = folder.toPromptBlock();
      if (block.isNotEmpty) parts.add(block);
    }
    final draft = draftText.trim();
    if (draft.isNotEmpty) parts.add(draft);
    return parts.join('\n\n');
  }

  List<String> _pendingPatchPaths(CodingThread? thread) {
    return [
      for (final patch
          in thread?.pendingPatches ?? const <CodingProposedPatch>[])
        if (patch.status == CodingPatchStatus.pending) patch.relativePath,
    ];
  }

  String _clipToolResult(String result) {
    final cap = state.harness.toolResultClipChars;
    if (result.length <= cap) return result;
    return '${result.substring(0, cap)}\n…';
  }

  /// 走査上限などで [rel] が索引から漏れた場合に補う（読み込み可否は拡張子で判定）。
  CodingWorkspaceIndex _ensureIndexedFile(
    CodingWorkspaceIndex scanned,
    String rel,
  ) {
    if (scanned.relativeFiles.contains(rel) ||
        scanned.relativeUnreadableFiles.contains(rel)) {
      return scanned;
    }
    final readable = CodingWorkspaceScan.isTextFile(rel);
    return CodingWorkspaceIndex(
      rootPath: scanned.rootPath,
      rootLabel: scanned.rootLabel,
      relativeFiles: readable
          ? [...scanned.relativeFiles, rel]
          : scanned.relativeFiles,
      relativeDirectories: scanned.relativeDirectories,
      relativeUnreadableFiles: readable
          ? scanned.relativeUnreadableFiles
          : [...scanned.relativeUnreadableFiles, rel],
      relativeSkippedDirectories: scanned.relativeSkippedDirectories,
      treeText: scanned.treeText,
      truncated: scanned.truncated,
      kind: scanned.kind,
    );
  }

  Future<CodingWorkspaceIndex> _scanWorkspace(
    String root, {
    CodingWorkspaceKind? forceKind,
  }) {
    return CodingWorkspaceScan.scan(
      root,
      listedFileLimit: state.harness.maxListedFiles,
      treeLineLimit: state.harness.maxTreeLines,
      forceKind: forceKind,
    );
  }

  CodingContextWarningLevel _warningFor(
    int used, {
    int? contextSize,
    CodingHarnessSettings? harness,
  }) {
    final limits = harness ?? state.harness;
    return CodingContextEstimator.levelFor(
      usedTokens: used,
      contextSize: contextSize ?? state.contextSize,
      warnRatio: limits.warnRatio,
      blockRatio: limits.blockRatio,
    );
  }

  /// P1: 古い対話をテンプレ要約に畳む。成功したら更新後スレッド、失敗なら null。
  CodingThread? _compactThread(CodingThread thread) {
    final built = CodingApiContextBuilder.buildTemplateCompact(
      messages: thread.messages,
      existingSummary: thread.compactedSummary,
      harness: state.harness,
    );
    if (built == null) return null;
    final upTo = built.upToExclusive;
    if (upTo <= thread.compactedUpToExclusive) return null;
    return thread.copyWith(
      compactedSummary: built.summary,
      compactedAt: DateTime.now(),
      compactedUpToExclusive: upTo,
      contextWarningLevel: CodingContextWarningLevel.compacted,
      updatedAt: DateTime.now(),
    );
  }

  Future<void> _onStarted(
    CodingAssistStarted event,
    Emitter<CodingAssistState> emit,
  ) async {
    final epoch = ++_sidecarEpoch;
    emit(state.copyWith(isLoading: true, clearError: true));
    String? error;
    String? mtpDraft;
    String? loadedMmproj;
    var llm = const LocalLlmConnectionSettings();
    var strata = const StrataConnectionSettings();
    var codingBackend = CodingLlmBackend.llamaCpp;
    int? strataCtx;
    var recent = <CodingRecentWorkspace>[];
    final uiFonts = _uiSettingsLocalDataSource.loadFontSizes();
    var harness = _uiSettingsLocalDataSource.loadHarness();
    final patternSelection = _uiSettingsLocalDataSource.loadPatternSelection();
    var appliedPatternSystem = _uiSettingsLocalDataSource
        .loadAppliedPatternSystem();
    final webLibraryDocs = _uiSettingsLocalDataSource
        .loadWebLibraryDocsEnabled();
    final webCommunitySearch = _uiSettingsLocalDataSource
        .loadWebCommunitySearchEnabled();
    final webUrlFetch = _uiSettingsLocalDataSource.loadWebUrlFetchEnabled();
    final outboundErrorLogs = _uiSettingsLocalDataSource
        .loadOutboundErrorLogsEnabled();
    final autoSleep = _uiSettingsLocalDataSource.loadAutoSleepSettings();
    final indentSize = _uiSettingsLocalDataSource.loadIndentSize();
    final novelSettings = _uiSettingsLocalDataSource.loadNovelSettings();
    final promptFavorites = _uiSettingsLocalDataSource.loadPromptFavorites();
    try {
      var settings = await _getConnectionSettings();
      // Agent=Strata なのに strata.enabled=false の旧設定を揃える
      if (settings.codingBackend == CodingLlmBackend.strata &&
          !settings.strata.enabled) {
        settings = settings.copyWith(
          strata: settings.strata.copyWith(enabled: true),
        );
        try {
          await _saveConnectionSettings(settings);
        } catch (_) {}
      }
      // 運用パターンの初回適用（14 DR-03）。サイドカー起動前に ctx／thinking／ハーネスを
      // コーディング系統のプロファイルへ揃える。2 回目以降は S11 等の手動変更を尊重する。
      if (appliedPatternSystem == null) {
        final profile = CodingPatternProfiles.of(
          CodingPatternSystem.coding,
          patternSelection.coding,
        );
        harness = profile.harness.normalized();
        if (settings.codingBackend == CodingLlmBackend.llamaCpp) {
          settings = settings.copyWith(
            localLlm: settings.localLlm.copyWith(
              codingContextSize: profile.contextSize,
              codingThinkingEnabled: profile.thinkingEnabled,
            ),
          );
        }
        appliedPatternSystem = CodingPatternSystem.coding;
        try {
          await _saveConnectionSettings(settings);
          await _uiSettingsLocalDataSource.saveHarness(harness);
          await _uiSettingsLocalDataSource.saveAppliedPatternSystem(
            CodingPatternSystem.coding,
          );
        } catch (_) {}
      }
      llm = settings.localLlm;
      strata = settings.strata;
      codingBackend = settings.codingBackend;

      final wantSidecar = _sidecarSession.wantRunning;
      final needSidecar =
          wantSidecar &&
          (codingBackend == CodingLlmBackend.strata || llm.enabled);
      // モデル待ちで画面全体を塞がない。ステータスだけ起動中にし、設定へは行ける。
      emit(
        state.copyWith(
          isLoading: false,
          isLlmBusy: needSidecar,
          sidecarReady: _sidecarSession.isReady,
          localLlm: llm,
          strata: strata,
          codingBackend: codingBackend,
          uiFontSizes: uiFonts,
          harness: harness,
          patternSelection: patternSelection,
          appliedPatternSystem: appliedPatternSystem,
          webLibraryDocsEnabled: webLibraryDocs,
          webCommunitySearchEnabled: webCommunitySearch,
          webUrlFetchEnabled: webUrlFetch,
          outboundErrorLogsEnabled: outboundErrorLogs,
          autoSleepSettings: autoSleep,
          indentSize: indentSize,
          novelSettings: novelSettings,
          promptFavorites: promptFavorites,
          agentStatusMessage: !wantSidecar
              ? 'ローカルLLMは未起動（フッターから起動可）'
              : needSidecar
              ? (codingBackend == CodingLlmBackend.strata
                    ? 'Strata を起動中（llama 停止）…'
                    : 'コーディング用モデルを起動中…')
              : 'ローカルLLMがOFFです',
        ),
      );
      if (wantSidecar) {
        final sidecar = await _sidecarCoordinator.apply(
          settings: settings,
          onStatus: (message) {
            debugPrint('[CodingLlm] $message');
          },
        );
        _sidecarSession.markFromApply(result: sidecar, backend: codingBackend);
        mtpDraft = sidecar.llamaDraft;
        loadedMmproj = sidecar.llamaMmproj;
        strataCtx = sidecar.strataContextSize;
        if (codingBackend == CodingLlmBackend.strata) {
          strata = strata.copyWith(enabled: true);
        }
        if (sidecar.error != null) {
          error = sidecar.error;
        }
      } else {
        _sidecarSession.isReady = false;
      }
    } catch (e) {
      error = '設定の読込に失敗: $e';
    }
    try {
      recent = await _repository.listRecentWorkspaces();
      // 保存済みの空「新規」を履歴から外す。
      await _repository.listSummaries();
    } catch (e) {
      error = error == null ? '$e' : '$error / $e';
    }

    if (epoch != _sidecarEpoch) return;

    final sidecarReady = _sidecarSession.isReady;
    final agentReady =
        sidecarReady &&
        switch (codingBackend) {
          CodingLlmBackend.llamaCpp => llm.isCodingUsable,
          CodingLlmBackend.strata => strata.hasEndpoint,
        };
    final effectiveStrataCtx = (strataCtx != null && strataCtx > 0)
        ? strataCtx
        : StrataPresets.defaultContextSize;
    final statusMessage = !_sidecarSession.wantRunning
        ? 'ローカルLLMは未起動（フッターから起動可）'
        : error != null
        ? 'モデルの起動に失敗しました'
        : !agentReady
        ? (codingBackend == CodingLlmBackend.strata
              ? 'Strata の接続先が未設定です'
              : 'ローカルLLMがOFFです')
        : codingBackend == CodingLlmBackend.strata
        ? 'Strata 準備完了（${strata.baseUrl}・ctx $effectiveStrataCtx）'
        : mtpDraft == null && loadedMmproj == null
        ? 'コーディング用モデル準備完了'
        : [
            if (mtpDraft != null) 'MTP 下書き係を併用します（$mtpDraft）',
            if (loadedMmproj != null) '画像入力: $loadedMmproj',
            if (mtpDraft == null && loadedMmproj == null) 'コーディング用モデル準備完了',
          ].join(' / ');

    emit(
      state.copyWith(
        isLoading: false,
        isLlmBusy: false,
        sidecarReady: sidecarReady,
        localLlm: llm,
        strata: strata,
        codingBackend: codingBackend,
        strataContextSize: strataCtx,
        clearStrataContextSize: strataCtx == null,
        uiFontSizes: uiFonts,
        harness: harness,
        patternSelection: patternSelection,
        appliedPatternSystem: appliedPatternSystem,
        webLibraryDocsEnabled: webLibraryDocs,
        webCommunitySearchEnabled: webCommunitySearch,
        webUrlFetchEnabled: webUrlFetch,
        outboundErrorLogsEnabled: outboundErrorLogs,
        autoSleepSettings: autoSleep,
        indentSize: indentSize,
        novelSettings: novelSettings,
        promptFavorites: promptFavorites,
        recentWorkspaces: recent,
        usedTokens: _estimateUsedTokens(
          messages: const [],
          draft: '',
          contextSize: codingBackend == CodingLlmBackend.strata
              ? effectiveStrataCtx
              : llm.codingContextSize,
          harness: harness,
        ),
        agentStatusMessage: statusMessage,
        mtpDraftFileName: mtpDraft,
        clearMtpDraft: mtpDraft == null,
        loadedMmprojFileName: loadedMmproj,
        clearLoadedMmproj: loadedMmproj == null,
        errorMessage: error,
        clearError: error == null,
      ),
    );
    symbolIndex?.applyHarness(state.harness);
  }

  Future<void> _onLlmStartRequested(
    CodingAssistLlmStartRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy || state.sidecarReady) return;
    final epoch = ++_sidecarEpoch;
    emit(
      state.copyWith(
        isLlmBusy: true,
        agentStatusMessage: state.codingBackend == CodingLlmBackend.strata
            ? 'Strata を起動中…'
            : 'コーディング用モデルを起動中…',
        clearError: true,
      ),
    );
    try {
      final sidecar = await _sidecarSession.start(
        onStatus: (message) {
          debugPrint('[CodingLlm] $message');
          if (!emit.isDone && epoch == _sidecarEpoch) {
            emit(state.copyWith(isLlmBusy: true, agentStatusMessage: message));
          }
        },
      );
      if (epoch != _sidecarEpoch || emit.isDone) return;
      final settings = await _getConnectionSettings();
      final llm = settings.localLlm;
      var strata = settings.strata;
      final codingBackend = settings.codingBackend;
      if (codingBackend == CodingLlmBackend.strata) {
        strata = strata.copyWith(enabled: true);
      }
      final strataCtx = sidecar.strataContextSize;
      final effectiveStrataCtx = (strataCtx != null && strataCtx > 0)
          ? strataCtx
          : StrataPresets.defaultContextSize;
      final ready = _sidecarSession.isReady;
      final statusMessage = sidecar.error != null
          ? 'モデルの起動に失敗しました'
          : !ready
          ? (codingBackend == CodingLlmBackend.strata
                ? 'Strata の接続先が未設定です'
                : 'ローカルLLMがOFFです')
          : codingBackend == CodingLlmBackend.strata
          ? 'Strata 準備完了（${strata.baseUrl}・ctx $effectiveStrataCtx）'
          : sidecar.llamaDraft == null && sidecar.llamaMmproj == null
          ? 'コーディング用モデル準備完了'
          : [
              if (sidecar.llamaDraft != null)
                'MTP 下書き係を併用します（${sidecar.llamaDraft}）',
              if (sidecar.llamaMmproj != null) '画像入力: ${sidecar.llamaMmproj}',
            ].join(' / ');
      emit(
        state.copyWith(
          isLlmBusy: false,
          sidecarReady: ready,
          localLlm: llm,
          strata: strata,
          codingBackend: codingBackend,
          strataContextSize: strataCtx,
          clearStrataContextSize: strataCtx == null,
          usedTokens: _estimateUsedTokens(
            contextSize: codingBackend == CodingLlmBackend.strata
                ? effectiveStrataCtx
                : llm.codingContextSize,
          ),
          agentStatusMessage: statusMessage,
          mtpDraftFileName: sidecar.llamaDraft,
          clearMtpDraft: sidecar.llamaDraft == null,
          loadedMmprojFileName: sidecar.llamaMmproj,
          clearLoadedMmproj: sidecar.llamaMmproj == null,
          errorMessage: sidecar.error,
          clearError: sidecar.error == null,
        ),
      );
    } catch (e) {
      _sidecarSession.isReady = false;
      if (epoch != _sidecarEpoch || emit.isDone) return;
      emit(
        state.copyWith(
          isLlmBusy: false,
          sidecarReady: false,
          errorMessage: 'ローカルLLMの起動に失敗: $e',
          agentStatusMessage: 'モデルの起動に失敗しました',
        ),
      );
    }
  }

  Future<void> _onLlmStopRequested(
    CodingAssistLlmStopRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy || !state.sidecarReady) return;
    final epoch = ++_sidecarEpoch;
    emit(
      state.copyWith(
        isLlmBusy: true,
        agentStatusMessage: 'ローカルLLMを停止しています…',
        clearError: true,
      ),
    );
    try {
      await _sidecarSession.stop(
        onStatus: (message) {
          debugPrint('[CodingLlm] $message');
        },
      );
      if (epoch != _sidecarEpoch || emit.isDone) return;
      emit(
        state.copyWith(
          isLlmBusy: false,
          sidecarReady: false,
          clearMtpDraft: true,
          clearLoadedMmproj: true,
          agentStatusMessage: 'ローカルLLMを停止しました（フッターから起動可）',
        ),
      );
    } catch (e) {
      _sidecarSession.wantRunning = false;
      _sidecarSession.isReady = false;
      if (epoch != _sidecarEpoch || emit.isDone) return;
      emit(
        state.copyWith(
          isLlmBusy: false,
          sidecarReady: false,
          errorMessage: 'ローカルLLMの停止に失敗: $e',
          agentStatusMessage: 'ローカルLLMの停止に失敗しました',
        ),
      );
    }
  }

  Future<void> _onAutoSleepSettingsChanged(
    CodingAssistAutoSleepSettingsChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = event.settings.normalized();
    try {
      await _uiSettingsLocalDataSource.saveAutoSleepSettings(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'スリープ設定の保存に失敗: $e'));
      return;
    }
    emit(state.copyWith(autoSleepSettings: next));
    if (!next.enabled) {
      if (_autoSleepArmed) {
        _disarmAutoSleep(emit, status: 'スリープ予定を停止しました');
      }
      return;
    }
    final cycleRunning =
        _autoCycleDepth > 0 && state.localLlm.codingAutoApplyPatches;
    if (!cycleRunning && !_autoSleepArmed) return;
    if (!_autoSleepArmed) {
      _autoSleepStartedAt = DateTime.now();
      _autoSleepDeadlineReached = false;
      _markAutoSleepArmed(true);
    }
    _scheduleAutoSleepTimer();
    emit(
      state.copyWith(
        autoSleepArmed: true,
        autoSleepDeadline: _autoSleepDeadlineFrom(next),
        clearAutoSleepDeadline: next.sleepAfterMinutes <= 0,
      ),
    );
  }

  // フォルダ未選択時、最近開いたフォルダ一覧から特定のフォルダを削除する機能
  // フォルダ未選択時、最近開いたフォルダ一覧から特定のフォルダを削除する機能
  Future<void> _onRemoveRecentWorkspace(
    CodingAssistRemoveRecentWorkspaceRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = event.rootPath.trim();
    if (root.isEmpty) return;
    try {
      await _repository.removeRecentWorkspace(root);
      final recent = await _repository.listRecentWorkspaces();
      emit(state.copyWith(recentWorkspaces: recent));
    } catch (e) {
      emit(state.copyWith(errorMessage: '最近開いたフォルダの削除に失敗: $e'));
    }
  }

  Future<void> _onFolderExpansionCaptured(
    CodingAssistFolderExpansionCaptured event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = event.workspaceRoot.trim();
    if (root.isEmpty) return;
    if (state.workspaceRoot != root) {
      try {
        final existing = await _repository.loadFolderExpansion(root);
        final merged = CodingFolderExpansion.merge(
          remembered: existing,
          visible: event.visible,
        );
        if (CodingFolderExpansion.same(existing, merged)) return;
        await _repository.saveFolderExpansion(root, merged);
      } catch (e) {
        if (!emit.isDone) {
          emit(state.copyWith(errorMessage: 'フォルダの展開状態の保存に失敗: $e'));
        }
      }
      return;
    }
    final merged = CodingFolderExpansion.merge(
      remembered: state.folderExpansion,
      visible: event.visible,
    );
    if (CodingFolderExpansion.same(state.folderExpansion, merged)) return;
    emit(state.copyWith(folderExpansion: merged));
    try {
      if (state.workspaceFolders.length > 1) {
        await _saveSplitExpansion(merged);
      } else {
        await _repository.saveFolderExpansion(root, merged);
      }
    } catch (e) {
      if (!emit.isDone) {
        emit(state.copyWith(errorMessage: 'フォルダの展開状態の保存に失敗: $e'));
      }
    }
  }

  Future<void> _saveSplitExpansion(Map<String, bool> merged) async {
    final labels = [for (final folder in state.workspaceFolders) folder.label];
    for (final folder in state.workspaceFolders) {
      final inner = <String, bool>{};
      for (final entry in merged.entries) {
        if (CodingWorkspaceSession.owningLabel(labels, entry.key) !=
            folder.label) {
          continue;
        }
        final stripped = CodingWorkspaceSession.removePrefix(
          folder.label,
          entry.key,
        );
        if (stripped.isEmpty) continue;
        inner[stripped] = entry.value;
      }
      final existing = await _repository.loadFolderExpansion(folder.rootPath);
      final next = CodingFolderExpansion.merge(
        remembered: existing,
        visible: inner,
      );
      if (CodingFolderExpansion.same(existing, next)) continue;
      await _repository.saveFolderExpansion(folder.rootPath, next);
    }
  }

  Future<void> _persistMovedFolderExpansion({
    required String workspaceRoot,
    required Map<String, bool>? previous,
    required Map<String, bool>? next,
    required Emitter<CodingAssistState> emit,
  }) async {
    if (next == null || identical(next, previous)) return;
    try {
      if (state.workspaceFolders.length > 1) {
        await _saveSplitExpansion(next);
      } else {
        await _repository.saveFolderExpansion(workspaceRoot, next);
      }
    } catch (e) {
      if (!emit.isDone) {
        emit(state.copyWith(errorMessage: 'フォルダの展開状態の保存に失敗: $e'));
      }
    }
  }

  void _onAutoSleepCancelled(
    CodingAssistAutoSleepCancelled event,
    Emitter<CodingAssistState> emit,
  ) {
    _disarmAutoSleep(emit, status: 'スリープ予定を停止しました');
  }

  Future<void> _onAutoSleepDeadlineReached(
    CodingAssistAutoSleepDeadlineReached event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (!_autoSleepArmed || _autoSleepInProgress) return;
    if (_autoCycleDepth > 0 || state.isGenerating) return;
    _autoSleepDeadlineReached = true;
    _cancelRequested = true;
    await _sleepAndDisarm(emit);
  }

  bool _beginAutoSleepCycle(Emitter<CodingAssistState> emit) {
    final settings = state.autoSleepSettings;
    if (!settings.enabled || !state.localLlm.codingAutoApplyPatches) {
      return false;
    }
    _markAutoSleepArmed(true);
    _autoSleepDeadlineReached = false;
    _autoSleepStartedAt = DateTime.now();
    _scheduleAutoSleepTimer();
    emit(
      state.copyWith(
        autoSleepArmed: true,
        autoSleepDeadline: _autoSleepDeadlineFrom(settings),
        clearAutoSleepDeadline: settings.sleepAfterMinutes <= 0,
      ),
    );
    return true;
  }

  Future<void> _finishAutoSleepCycle(Emitter<CodingAssistState> emit) async {
    if (emit.isDone || !_autoSleepArmed || _autoSleepInProgress) return;
    final sleep = CodingAutoSleepPolicy.sleepOnCycleEnd(
      settings: state.autoSleepSettings,
      armed: true,
      deadlineReached: _autoSleepDeadlineReached,
      stoppedByUser: _cancelRequested && !_autoSleepDeadlineReached,
    );
    if (sleep) {
      await _sleepAndDisarm(emit);
      return;
    }
    final waitingForTimer =
        state.autoSleepSettings.sleepAfterMinutes > 0 &&
        _autoSleepTimer != null;
    if (!waitingForTimer) {
      _disarmAutoSleep(emit);
    }
  }

  void _scheduleAutoSleepTimer() {
    _autoSleepTimer?.cancel();
    _autoSleepTimer = null;
    final settings = state.autoSleepSettings;
    final started = _autoSleepStartedAt;
    if (!_autoSleepArmed ||
        started == null ||
        settings.sleepAfterMinutes <= 0) {
      return;
    }
    final deadline = started.add(Duration(minutes: settings.sleepAfterMinutes));
    final delay = deadline.difference(DateTime.now());
    _autoSleepTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!_autoSleepArmed || _autoSleepInProgress) return;
      _autoSleepDeadlineReached = true;
      _cancelRequested = true;
      if (_autoCycleDepth == 0) {
        add(const CodingAssistAutoSleepDeadlineReached());
      }
    });
  }

  DateTime? _autoSleepDeadlineFrom(CodingAutoSleepSettings settings) {
    final started = _autoSleepStartedAt;
    if (started == null || settings.sleepAfterMinutes <= 0) return null;
    return started.add(Duration(minutes: settings.sleepAfterMinutes));
  }

  void _disarmAutoSleep(Emitter<CodingAssistState> emit, {String? status}) {
    _autoSleepTimer?.cancel();
    _autoSleepTimer = null;
    _autoSleepDeadlineReached = false;
    _autoSleepStartedAt = null;
    _markAutoSleepArmed(false);
    if (emit.isDone) return;
    emit(
      state.copyWith(
        autoSleepArmed: false,
        clearAutoSleepDeadline: true,
        agentStatusMessage: status,
      ),
    );
  }

  Future<void> _sleepAndDisarm(Emitter<CodingAssistState> emit) async {
    if (_autoSleepInProgress) return;
    _autoSleepInProgress = true;
    _autoSleepTimer?.cancel();
    _autoSleepTimer = null;
    _cancelRequested = true;
    _autoSleepStartedAt = null;
    _markAutoSleepArmed(false);
    if (!emit.isDone) {
      emit(
        state.copyWith(
          autoSleepArmed: false,
          clearAutoSleepDeadline: true,
          agentStatusMessage: '停止してスリープします…',
        ),
      );
    }
    final error = await CodingSystemSleeper.sleepNow();
    _autoSleepDeadlineReached = false;
    _autoSleepInProgress = false;
    _cancelRequested = false;
    if (error != null && !emit.isDone) {
      emit(state.copyWith(errorMessage: error, agentStatusMessage: error));
    }
  }

  Future<void> _onUiFontSizesChanged(
    CodingAssistUiFontSizesChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = event.sizes.copyWith();
    emit(state.copyWith(uiFontSizes: next));
    try {
      await _uiSettingsLocalDataSource.saveFontSizes(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'フォントサイズの保存に失敗: $e'));
    }
  }

  Future<void> _onHarnessChanged(
    CodingAssistHarnessChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = event.settings.normalized();
    if (state.harness == next) return;
    final used = _estimateUsedTokens(harness: next);
    emit(
      state.copyWith(
        harness: next,
        usedTokens: used,
        warningLevel: _warningFor(used, harness: next),
      ),
    );
    symbolIndex?.applyHarness(next);
    try {
      await _uiSettingsLocalDataSource.saveHarness(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'ハーネス設定の保存に失敗: $e'));
    }
  }

  /// 運用パターンの選択。選択は常に保存し、現在の系統と同じときは展開する。
  Future<void> _onPatternChanged(
    CodingAssistPatternChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final selection = state.patternSelection.withLevel(
      event.system,
      event.level,
    );
    if (selection != state.patternSelection) {
      emit(state.copyWith(patternSelection: selection));
      try {
        await _uiSettingsLocalDataSource.savePatternSelection(selection);
      } catch (e) {
        emit(state.copyWith(errorMessage: 'パターンの保存に失敗: $e'));
      }
    }
    final activeSystem = CodingPatternProfiles.systemFor(state.index?.kind);
    if (event.force || event.system == activeSystem) {
      await _applyPatternProfile(emit, event.system, event.level);
    }
  }

  /// プロファイルを ctx／thinking／ハーネスへ展開する（14 DR-03／DR-07）。
  ///
  /// 生成中・サーバ切替中は何もしない（[state.appliedPatternSystem] を変えないので
  /// 次の機会に再試行される）。ctx／thinking が変わるときだけ `llama-server` を再起動する。
  Future<void> _applyPatternProfile(
    Emitter<CodingAssistState> emit,
    CodingPatternSystem system,
    CodingPatternLevel level,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    final profile = CodingPatternProfiles.of(system, level);
    final harness = profile.harness.normalized();
    final label = '${system.label}・${level.label}';

    // 1. ハーネス（再起動不要）。
    emit(
      state.copyWith(
        harness: harness,
        appliedPatternSystem: system,
        usedTokens: _estimateUsedTokens(harness: harness),
        warningLevel: _warningFor(
          _estimateUsedTokens(harness: harness),
          harness: harness,
        ),
        agentStatusMessage: 'パターン: $label',
      ),
    );
    symbolIndex?.applyHarness(harness);
    try {
      await _uiSettingsLocalDataSource.saveHarness(harness);
      await _uiSettingsLocalDataSource.saveAppliedPatternSystem(system);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'パターン設定の保存に失敗: $e'));
    }

    // 2. ctx／thinking は llama.cpp のみ（Strata は ctx をサーバ側が持つ）。
    if (state.codingBackend != CodingLlmBackend.llamaCpp) return;
    var busy = false;
    try {
      final settings = await _getConnectionSettings();
      final previous = settings.localLlm;
      if (previous.codingContextSize == profile.contextSize &&
          previous.codingThinkingEnabled == profile.thinkingEnabled) {
        return;
      }
      final llm = previous.copyWith(
        codingContextSize: profile.contextSize,
        codingThinkingEnabled: profile.thinkingEnabled,
      );
      await _saveConnectionSettings(settings.copyWith(localLlm: llm));
      if (emit.isDone) return;
      if (!previous.isCodingUsable) {
        // モデル未設定／OFF のときは起動せず、設定だけ反映する。
        emit(state.copyWith(localLlm: llm));
        return;
      }
      if (!_sidecarSession.wantRunning) {
        final used = _estimateUsedTokens(
          harness: harness,
          contextSize: llm.codingContextSize,
        );
        emit(
          state.copyWith(
            localLlm: llm,
            usedTokens: used,
            warningLevel: _warningFor(
              used,
              harness: harness,
              contextSize: llm.codingContextSize,
            ),
            agentStatusMessage: 'パターン: $label（設定保存・停止中のためサーバ未反映）',
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          isLlmBusy: true,
          agentStatusMessage: 'パターン: $label（ctx ${profile.contextSize}）を適用中…',
        ),
      );
      busy = true;
      // previous を渡さないと forceRestart にならない（思考切替と同じ）。
      final launched = await _localLlmServerLauncher.applySettings(
        settings: llm.forServer(),
        previous: previous.forServer(),
        isHealthy: _localLlmClient.isReachable,
        onStatus: (message) {
          if (!emit.isDone) {
            emit(state.copyWith(isLlmBusy: true, agentStatusMessage: message));
          }
        },
      );
      if (emit.isDone) return;
      _sidecarSession.isReady = true;
      final used = _estimateUsedTokens(
        harness: harness,
        contextSize: llm.codingContextSize,
      );
      emit(
        state.copyWith(
          localLlm: llm,
          isLlmBusy: false,
          sidecarReady: true,
          usedTokens: used,
          warningLevel: _warningFor(
            used,
            harness: harness,
            contextSize: llm.codingContextSize,
          ),
          agentStatusMessage: 'パターン: $label（ctx ${llm.codingContextSize}）',
          mtpDraftFileName: launched.mtpDraftFileName,
          clearMtpDraft: launched.mtpDraftFileName == null,
          loadedMmprojFileName: launched.mmprojFileName,
          clearLoadedMmproj: launched.mmprojFileName == null,
        ),
      );
      busy = false;
    } catch (e) {
      if (!emit.isDone) {
        emit(state.copyWith(isLlmBusy: false, errorMessage: 'パターン適用失敗: $e'));
      }
      busy = false;
    } finally {
      if (busy && !emit.isDone) {
        emit(state.copyWith(isLlmBusy: false));
      }
    }
  }

  Future<void> _onIndentSizeChanged(
    CodingAssistIndentSizeChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = event.indentSize == 2 ? 2 : 4;
    if (state.indentSize == next) return;
    emit(state.copyWith(indentSize: next));
    try {
      await _uiSettingsLocalDataSource.saveIndentSize(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'インデント設定の保存に失敗: $e'));
    }
  }

  Future<void> _onNovelSettingsChanged(
    CodingAssistNovelSettingsChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = event.settings.copyWith();
    if (next == state.novelSettings) return;
    emit(state.copyWith(novelSettings: next));
    try {
      await _uiSettingsLocalDataSource.saveNovelSettings(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: '小説設定の保存に失敗: $e'));
    }
  }

  Future<void> _onNovelKeywordsReload(
    CodingAssistNovelKeywordsReloadRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot?.trim();
    if (root == null || root.isEmpty) return;
    if (state.index?.kind != CodingWorkspaceKind.novel) return;
    try {
      final text = await CodingNovelKeywords.ensureFile(root);
      final index = await _scanWorkspace(
        root,
        forceKind: CodingWorkspaceKind.novel,
      );
      final folders = state.workspaceFolders;
      final path = folders.length > 1
          ? CodingWorkspaceSession.qualify(
              folders,
              folders.first,
              CodingNovelKeywords.relativePath,
            )
          : CodingNovelKeywords.relativePath;
      final tabs = [
        for (final tab in state.openTabs)
          if (tab.relativePath == path)
            CodingOpenTab(relativePath: path, content: text, dirty: false)
          else
            tab,
      ];
      final withIndex = _withFolderIndex(state, root, index);
      emit(
        withIndex.copyWith(
          novelKeywordsContent: text,
          openTabs: tabs,
          bumpEditorBufferEpoch: tabs.any((t) => t.relativePath == path),
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'キーワードの読込に失敗: $e'));
    }
  }

  Future<void> _onPromptFavoriteToggled(
    CodingAssistPromptFavoriteToggled event,
    Emitter<CodingAssistState> emit,
  ) async {
    final next = CodingPromptAction.toggleFavorite(
      current: state.promptFavorites,
      action: event.action,
    );
    if (next == null) {
      emit(
        state.copyWith(
          errorMessage: 'お気に入りは${CodingPromptAction.maxFavorites}つまでです',
        ),
      );
      return;
    }
    emit(state.copyWith(promptFavorites: next, clearError: true));
    try {
      await _uiSettingsLocalDataSource.savePromptFavorites(next);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'お気に入りの保存に失敗: $e'));
    }
  }

  void _onPromptActionToggled(
    CodingAssistPromptActionToggled event,
    Emitter<CodingAssistState> emit,
  ) {
    final action = event.action;
    if (action == CodingPromptAction.attachSelection) return;
    final toggled = CodingPromptAction.toggleApplied(
      current: state.appliedPromptActions,
      action: action,
    );
    final removing = !toggled.applied.contains(action);
    final status = removing
        ? '適用解除: ${action.shortLabel}'
        : toggled.removed.isEmpty
        ? '適用: ${action.shortLabel}'
        : '適用: ${action.shortLabel}'
              '（${toggled.removed.map((item) => item.shortLabel).join('、')}は外しました）';
    emit(
      state.copyWith(
        appliedPromptActions: toggled.applied,
        clearError: true,
        agentStatusMessage: status,
      ),
    );
  }

  Future<void> _onOpenWorkspace(
    CodingAssistOpenWorkspaceRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    await _openRoots(emit, [event.rootPath], forceKind: event.forceKind);
  }

  Future<void> _onOpenWorkspaceSet(
    CodingAssistOpenWorkspaceSetRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    await _openRoots(emit, event.roots);
  }

  Future<void> _openRoots(
    Emitter<CodingAssistState> emit,
    List<String> rawRoots, {
    CodingWorkspaceKind? forceKind,
  }) async {
    final roots = <String>[];
    for (final raw in rawRoots) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      if (roots.any(
        (have) =>
            CodingWorkspaceSession.compareKey(have) ==
            CodingWorkspaceSession.compareKey(path),
      )) {
        continue;
      }
      roots.add(path);
      if (roots.length >= CodingWorkspaceSession.maxFolders) break;
    }
    if (roots.isEmpty) return;
    await _writeUnsavedBackups();
    _resetFlutterVerifyCycle();
    emit(state.copyWith(workspaceStatusMessage: '索引を作成中…', clearError: true));
    try {
      final scanned = <CodingWorkspaceFolder>[];
      for (var i = 0; i < roots.length; i++) {
        final root = roots[i];
        final kind = i == 0 ? forceKind : null;
        if (kind == CodingWorkspaceKind.novel) {
          await CodingWorkspaceKindDetect.ensureNovelMarker(root);
        }
        var index = await _scanWorkspace(root, forceKind: kind);
        if (i == 0 && index.kind == CodingWorkspaceKind.novel) {
          await CodingNovelKeywords.ensureFile(root);
          await CodingNovelAgentRules.ensure(root);
          index = await _scanWorkspace(
            root,
            forceKind: CodingWorkspaceKind.novel,
          );
        }
        final branch = await CodingGit.currentBranch(root);
        scanned.add(
          CodingWorkspaceFolder(
            rootPath: root,
            label: p.basename(root),
            index: index,
            gitBranch: branch,
          ),
        );
      }
      final folders = CodingWorkspaceSession.assignLabels(scanned);
      final anchor = folders.first;
      final index = anchor.index;
      String? novelKeywords;
      if (index.kind == CodingWorkspaceKind.novel) {
        novelKeywords = await CodingNovelKeywords.ensureFile(anchor.rootPath);
      }
      await _repository.rememberWorkspaceRoots([
        for (final folder in folders) folder.rootPath,
      ]);
      final recent = await _repository.listRecentWorkspaces();
      final folderExpansion = await _loadFolderExpansion(folders);
      final thread = CodingThread(
        id: const Uuid().v4(),
        title: CodingThread.placeholderTitle,
        workspaceRootPath: anchor.rootPath,
        workspaceRoots: [for (final folder in folders) folder.rootPath],
        messages: const [],
        updatedAt: DateTime.now(),
      );
      final fileCount = folders.fold<int>(
        0,
        (sum, folder) => sum + folder.index.relativeFiles.length,
      );
      final restored = [
        ...await _restoredUnsavedTabs(folders),
        ..._externalTabsOf(state.openTabs),
      ];
      if (restored.isNotEmpty && index.kind == CodingWorkspaceKind.novel) {
        final label = folders.length > 1 ? anchor.label : null;
        for (final tab in restored) {
          if (CodingNovelKeywords.isKeywordsPath(
            tab.relativePath,
            workspaceLabel: label,
          )) {
            novelKeywords = tab.content;
          }
        }
      }
      final opened = folders.length == 1
          ? '${index.rootLabel}・'
                '${CodingWorkspaceKindDetect.displayLabel(index.kind)}'
                '（${index.relativeFiles.length} files）'
          : '${anchor.label}・'
                '${CodingWorkspaceKindDetect.displayLabel(index.kind)}'
                ' ほか ${folders.length - 1} フォルダ'
                '（$fileCount files）';
      emit(
        state.copyWith(
          workspaceRoot: anchor.rootPath,
          workspaceFolders: folders,
          gitBranch: anchor.gitBranch,
          clearGitBranch: anchor.gitBranch == null,
          index: index,
          openTabs: restored,
          activeTabPath: restored.isEmpty ? null : restored.first.relativePath,
          clearActiveTab: restored.isEmpty,
          bumpEditorBufferEpoch: restored.isNotEmpty,
          novelKeywordsContent: novelKeywords,
          clearNovelKeywordsContent: novelKeywords == null,
          thread: thread,
          pendingPatches: const [],
          screenDesignCards: const [],
          clearScreenDesignQuestion: true,
          recentWorkspaces: recent,
          folderExpansion: folderExpansion,
          clearFolderExpansion: folderExpansion == null,
          isHistoryOpen: false,
          isEditingLastUser: false,
          clearAttachedSelection: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
          clearPendingImages: true,
          clearAppliedPromptActions: true,
          usedTokens: _estimateUsedTokens(
            messages: const [],
            draft: state.draft,
            workspaceRoot: anchor.rootPath,
            index: index,
            clearAttached: true,
            clearAttachedOpenFiles: true,
            clearAttachedFolderStructures: true,
          ),
          workspaceStatusMessage: restored.isEmpty
              ? opened
              : '$opened／未保存のバックアップを ${restored.length} 件復元',
        ),
      );
      if (restored.isNotEmpty) _scheduleUnsavedBackup();
      await _repository.saveThread(thread);
      final patternSystem = CodingPatternProfiles.systemFor(index.kind);
      if (patternSystem != state.appliedPatternSystem) {
        await _applyPatternProfile(
          emit,
          patternSystem,
          state.patternSelection.levelOf(patternSystem),
        );
      }
    } catch (e) {
      emit(state.copyWith(errorMessage: '$e', clearWorkspaceStatus: true));
    }
  }

  Future<void> _onAddWorkspaceFolder(
    CodingAssistAddWorkspaceFolderRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final candidate = event.rootPath.trim();
    if (candidate.isEmpty) return;
    if (state.workspaceRoot == null || state.workspaceFolders.isEmpty) {
      await _openRoots(emit, [candidate]);
      return;
    }
    final reason = CodingWorkspaceSession.rejection(
      existing: state.workspaceFolders,
      candidate: candidate,
    );
    if (reason != null) {
      emit(state.copyWith(workspaceStatusMessage: reason, clearError: true));
      return;
    }
    emit(state.copyWith(workspaceStatusMessage: '索引を作成中…', clearError: true));
    try {
      final index = await _scanWorkspace(candidate);
      final branch = await CodingGit.currentBranch(candidate);
      final used = state.workspaceFolders.map((f) => f.label).toSet();
      final label = CodingWorkspaceSession.labelFor(candidate, used);
      final added = CodingWorkspaceFolder(
        rootPath: candidate,
        label: label,
        index: index,
        gitBranch: branch,
      );
      final before = state.workspaceFolders;
      final folders = [...before, added];
      final becameMulti = before.length == 1;
      final anchorLabel = folders.first.label;
      final expansion = await _expansionForAddedFolder(
        folders: folders,
        added: added,
        becameMulti: becameMulti,
      );
      final thread = state.thread?.copyWith(
        workspaceRoots: [for (final folder in folders) folder.rootPath],
      );
      if (thread != null && thread.persists) {
        await _repository.saveThread(thread);
      }
      await _repository.rememberWorkspaceRoots([
        for (final folder in folders) folder.rootPath,
      ]);
      final recent = await _repository.listRecentWorkspaces();
      final baseLabel = CodingWorkspaceKindDetect.displayLabel(
        folders.first.kind,
      );
      final addedLabel = CodingWorkspaceKindDetect.displayLabel(added.kind);
      final status = added.kind == folders.first.kind
          ? '追加: ${added.label}（$addedLabel）'
          : '追加: ${added.label}（$addedLabel）。ベース機能は $baseLabel のままです';
      emit(
        state.copyWith(
          workspaceFolders: folders,
          thread: thread,
          recentWorkspaces: recent,
          folderExpansion: expansion,
          clearFolderExpansion: expansion == null,
          openTabs: becameMulti
              ? [
                  for (final tab in state.openTabs)
                    tab.copyWith(
                      relativePath: _workspaceTabPathAfterPrefix(
                        tab.relativePath,
                        anchorLabel,
                      ),
                    ),
                ]
              : state.openTabs,
          activeTabPath: becameMulti && state.activeTabPath != null
              ? _workspaceTabPathAfterPrefix(state.activeTabPath!, anchorLabel)
              : state.activeTabPath,
          pendingPatches: becameMulti
              ? [
                  for (final patch in state.pendingPatches)
                    patch.copyWith(
                      relativePath: CodingWorkspaceSession.addPrefix(
                        anchorLabel,
                        patch.relativePath,
                      ),
                    ),
                ]
              : state.pendingPatches,
          attachedSelection: becameMulti && state.attachedSelection != null
              ? CodingAttachedSelection(
                  relativePath: CodingWorkspaceSession.addPrefix(
                    anchorLabel,
                    state.attachedSelection!.relativePath,
                  ),
                  startLine: state.attachedSelection!.startLine,
                  endLine: state.attachedSelection!.endLine,
                  selectedText: state.attachedSelection!.selectedText,
                )
              : state.attachedSelection,
          attachedOpenFiles: becameMulti
              ? [
                  for (final file in state.attachedOpenFiles)
                    CodingAttachedOpenFile(
                      relativePath: CodingWorkspaceSession.addPrefix(
                        anchorLabel,
                        file.relativePath,
                      ),
                      content: file.content,
                    ),
                ]
              : state.attachedOpenFiles,
          attachedFolderStructures: becameMulti
              ? [
                  for (final item in state.attachedFolderStructures)
                    CodingAttachedFolderStructure(
                      relativePath: CodingWorkspaceSession.addPrefix(
                        anchorLabel,
                        item.relativePath,
                      ),
                      block: item.block,
                    ),
                ]
              : state.attachedFolderStructures,
          treeRevealPath: becameMulti && (state.treeRevealPath ?? '').isNotEmpty
              ? CodingWorkspaceSession.addPrefix(
                  anchorLabel,
                  state.treeRevealPath!,
                )
              : state.treeRevealPath,
          workspaceStatusMessage: status,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '$e', clearWorkspaceStatus: true));
    }
  }

  Future<void> _onRemoveWorkspaceFolder(
    CodingAssistRemoveWorkspaceFolderRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final target = event.rootPath.trim();
    if (target.isEmpty) return;
    final folders = state.workspaceFolders;
    final index = folders.indexWhere(
      (folder) =>
          CodingWorkspaceSession.compareKey(folder.rootPath) ==
          CodingWorkspaceSession.compareKey(target),
    );
    if (index < 0) return;
    await _writeUnsavedBackups();
    final removed = folders[index];
    final rest = [...folders]..removeAt(index);
    if (rest.isEmpty) {
      _resetFlutterVerifyCycle();
      final keptExternal = _externalTabsOf(state.openTabs);
      final activeExternal =
          state.activeTabPath != null &&
              codingIsExternalTabPath(state.activeTabPath!)
          ? state.activeTabPath
          : (keptExternal.isEmpty ? null : keptExternal.last.relativePath);
      emit(
        state.copyWith(
          clearWorkspace: true,
          clearIndex: true,
          clearGitBranch: true,
          clearThread: true,
          openTabs: keptExternal,
          activeTabPath: activeExternal,
          clearActiveTab: activeExternal == null,
          pendingPatches: const [],
          screenDesignCards: const [],
          clearScreenDesignQuestion: true,
          clearFolderExpansion: true,
          clearAttachedSelection: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
          clearPendingImages: true,
          clearAppliedPromptActions: true,
          workspaceStatusMessage: 'ワークスペースを閉じました',
          clearError: true,
        ),
      );
      return;
    }
    final anchorChanged = index == 0;
    String? remap(String path) => _remapWorkspacePathAfterRemoval(
      path: path,
      removed: removed,
      before: folders,
      rest: rest,
    );
    final keptTabs = <CodingOpenTab>[
      for (final tab in state.openTabs)
        if (codingIsExternalTabPath(tab.relativePath))
          tab
        else if (remap(tab.relativePath) case final next?)
          tab.copyWith(relativePath: next),
    ];
    String? active = state.activeTabPath == null
        ? null
        : codingIsExternalTabPath(state.activeTabPath!)
        ? state.activeTabPath
        : remap(state.activeTabPath!);
    if (state.activeTabPath != null && active == null) {
      active = keptTabs.isEmpty ? null : keptTabs.last.relativePath;
    }
    final keptPatches = <CodingProposedPatch>[
      for (final patch in state.pendingPatches)
        if (remap(patch.relativePath) case final next?)
          patch.copyWith(relativePath: next),
    ];
    final keptOpenFiles = <CodingAttachedOpenFile>[
      for (final file in state.attachedOpenFiles)
        if (remap(file.relativePath) case final next?)
          CodingAttachedOpenFile(relativePath: next, content: file.content),
    ];
    final keptStructures = <CodingAttachedFolderStructure>[
      for (final item in state.attachedFolderStructures)
        if (remap(item.relativePath) case final next?)
          CodingAttachedFolderStructure(relativePath: next, block: item.block),
    ];
    final previousSelection = state.attachedSelection;
    final selectionPath = previousSelection == null
        ? null
        : remap(previousSelection.relativePath);
    final keptSelection = previousSelection == null || selectionPath == null
        ? null
        : CodingAttachedSelection(
            relativePath: selectionPath,
            startLine: previousSelection.startLine,
            endLine: previousSelection.endLine,
            selectedText: previousSelection.selectedText,
          );
    final reveal = state.treeRevealPath == null
        ? null
        : remap(state.treeRevealPath!);
    final anchor = rest.first;
    final thread = state.thread?.copyWith(
      workspaceRootPath: anchor.rootPath,
      workspaceRoots: [for (final folder in rest) folder.rootPath],
    );
    if (thread != null && thread.persists) {
      await _repository.saveThread(thread);
    }
    await _repository.rememberWorkspaceRoots([
      for (final folder in rest) folder.rootPath,
    ]);
    final recent = await _repository.listRecentWorkspaces();
    if (anchorChanged) _resetFlutterVerifyCycle();
    String? novelKeywords = state.novelKeywordsContent;
    var clearNovelKeywords = false;
    if (anchorChanged) {
      if (anchor.kind == CodingWorkspaceKind.novel) {
        try {
          novelKeywords = await CodingNovelKeywords.ensureFile(anchor.rootPath);
          await CodingNovelAgentRules.ensure(anchor.rootPath);
        } catch (_) {
          novelKeywords = null;
          clearNovelKeywords = true;
        }
      } else {
        novelKeywords = null;
        clearNovelKeywords = true;
      }
    }
    emit(
      state.copyWith(
        workspaceRoot: anchor.rootPath,
        workspaceFolders: rest,
        index: anchor.index,
        gitBranch: anchor.gitBranch,
        clearGitBranch: anchor.gitBranch == null,
        openTabs: keptTabs,
        activeTabPath: active,
        clearActiveTab: active == null,
        thread: thread,
        recentWorkspaces: recent,
        folderExpansion: _expansionAfterRemoval(
          previous: state.folderExpansion,
          removed: removed,
          before: folders,
          rest: rest,
        ),
        pendingPatches: keptPatches,
        attachedSelection: keptSelection,
        clearAttachedSelection: keptSelection == null,
        attachedOpenFiles: keptOpenFiles,
        attachedFolderStructures: keptStructures,
        treeRevealPath: reveal,
        clearTreeRevealPath: reveal == null,
        novelKeywordsContent: novelKeywords,
        clearNovelKeywordsContent: clearNovelKeywords,
        workspaceStatusMessage: anchorChanged
            ? 'ベースを ${anchor.label}'
                  '（${CodingWorkspaceKindDetect.displayLabel(anchor.kind)}）'
                  'に切り替えました'
            : '外しました: ${removed.label}',
        clearError: true,
      ),
    );
    if (anchorChanged) {
      final patternSystem = CodingPatternProfiles.systemFor(anchor.kind);
      if (patternSystem != state.appliedPatternSystem) {
        await _applyPatternProfile(
          emit,
          patternSystem,
          state.patternSelection.levelOf(patternSystem),
        );
      }
    }
  }

  Future<Map<String, bool>?> _loadFolderExpansion(
    List<CodingWorkspaceFolder> folders,
  ) async {
    if (folders.isEmpty) return null;
    if (folders.length == 1) {
      return _repository.loadFolderExpansion(folders.first.rootPath);
    }
    final merged = <String, bool>{};
    var any = false;
    for (final folder in folders) {
      final stored = await _repository.loadFolderExpansion(folder.rootPath);
      if (stored == null) continue;
      any = true;
      for (final entry in stored.entries) {
        merged[CodingWorkspaceSession.addPrefix(folder.label, entry.key)] =
            entry.value;
      }
    }
    return any ? merged : null;
  }

  Future<Map<String, bool>?> _expansionForAddedFolder({
    required List<CodingWorkspaceFolder> folders,
    required CodingWorkspaceFolder added,
    required bool becameMulti,
  }) async {
    final merged = <String, bool>{};
    if (becameMulti) {
      final anchor = folders.first;
      final current = state.folderExpansion;
      if (current != null) {
        for (final entry in current.entries) {
          merged[CodingWorkspaceSession.addPrefix(anchor.label, entry.key)] =
              entry.value;
        }
      }
    } else if (state.folderExpansion != null) {
      merged.addAll(state.folderExpansion!);
    }
    final stored = await _repository.loadFolderExpansion(added.rootPath);
    if (stored != null) {
      for (final entry in stored.entries) {
        merged[CodingWorkspaceSession.addPrefix(added.label, entry.key)] =
            entry.value;
      }
    }
    if (merged.isEmpty && state.folderExpansion == null && stored == null) {
      return null;
    }
    return merged;
  }

  Map<String, bool>? _expansionAfterRemoval({
    required Map<String, bool>? previous,
    required CodingWorkspaceFolder removed,
    required List<CodingWorkspaceFolder> before,
    required List<CodingWorkspaceFolder> rest,
  }) {
    if (previous == null || before.length <= 1) return null;
    final next = <String, bool>{};
    for (final entry in previous.entries) {
      final mapped = _remapWorkspacePathAfterRemoval(
        path: entry.key,
        removed: removed,
        before: before,
        rest: rest,
      );
      if (mapped == null || mapped.isEmpty) continue;
      next[mapped] = entry.value;
    }
    return next;
  }

  /// 外したフォルダのパスは捨て、1件に戻るときは残った接頭辞を外す。
  String? _remapWorkspacePathAfterRemoval({
    required String path,
    required CodingWorkspaceFolder removed,
    required List<CodingWorkspaceFolder> before,
    required List<CodingWorkspaceFolder> rest,
  }) {
    final owner = CodingWorkspaceSession.owningLabel([
      for (final folder in before) folder.label,
    ], path);
    if (owner != null && owner == removed.label) return null;
    if (rest.length == 1) {
      final stripped = CodingWorkspaceSession.removePrefix(
        rest.first.label,
        path,
      );
      return stripped.isEmpty ? null : stripped;
    }
    return path;
  }

  bool _isNovelKeywordsPath(String path) {
    final folders = state.workspaceFolders;
    final label = folders.length > 1 ? folders.first.label : null;
    return CodingNovelKeywords.isKeywordsPath(path, workspaceLabel: label);
  }

  CodingWorkspaceLocation? _locationOf(String workspacePath) {
    if (codingIsExternalTabPath(workspacePath)) return null;
    final folders = state.workspaceFolders;
    if (folders.isEmpty) {
      final root = state.workspaceRoot;
      if (root == null || root.isEmpty) return null;
      final index = state.index;
      if (index == null) return null;
      return CodingWorkspaceSession.locate(
        folders: [
          CodingWorkspaceFolder(
            rootPath: root,
            label: index.rootLabel,
            index: index,
            gitBranch: state.gitBranch,
          ),
        ],
        workspacePath: workspacePath,
      );
    }
    return CodingWorkspaceSession.resolveLocation(
      folders: folders,
      workspacePath: workspacePath,
    );
  }

  String? _absoluteOf(String workspacePath) {
    if (codingIsExternalTabPath(workspacePath)) {
      return p.normalize(workspacePath);
    }
    return _locationOf(workspacePath)?.absolute;
  }

  File? _fileAt(String workspacePath) {
    final abs = _absoluteOf(workspacePath);
    if (abs == null) return null;
    return File(abs);
  }

  CodingOpenTab? _tabByPath(String path) {
    return state.openTabs.where((t) => t.relativePath == path).firstOrNull;
  }

  List<CodingOpenTab> _externalTabsOf(Iterable<CodingOpenTab> tabs) {
    return [
      for (final tab in tabs)
        if (codingIsExternalTabPath(tab.relativePath)) tab,
    ];
  }

  String _workspaceTabPathAfterPrefix(String path, String anchorLabel) {
    if (codingIsExternalTabPath(path)) return path;
    return CodingWorkspaceSession.addPrefix(anchorLabel, path);
  }

  void _scheduleUnsavedBackup() {
    if (_suppressUnsavedBackup || _unsavedBackupTimer != null) return;
    _unsavedBackupTimer = Timer.periodic(CodingUnsavedBackup.interval, (_) {
      if (isClosed) return;
      add(const CodingAssistUnsavedBackupTick());
    });
  }

  void _stopUnsavedBackupTimer() {
    _unsavedBackupTimer?.cancel();
    _unsavedBackupTimer = null;
  }

  void _syncUnsavedBackupTimer() {
    if (_suppressUnsavedBackup) {
      _stopUnsavedBackupTimer();
      return;
    }
    if (state.openTabs.any((tab) => tab.dirty)) {
      _scheduleUnsavedBackup();
    } else {
      _stopUnsavedBackupTimer();
    }
  }

  Future<void> _writeUnsavedBackups() async {
    if (_suppressUnsavedBackup) return;
    final dirty = [
      for (final tab in state.openTabs)
        if (tab.dirty) tab,
    ];
    for (final tab in dirty) {
      if (_suppressUnsavedBackup) return;
      await _writeUnsavedBackup(tab.relativePath, tab.content);
    }
  }

  Future<void> _writeUnsavedBackup(String workspacePath, String content) async {
    final loc = _locationOf(workspacePath);
    if (loc == null) return;
    try {
      await CodingUnsavedBackup.write(
        workspaceRoot: loc.rootPath,
        innerRelative: loc.innerRelative,
        content: content,
      );
    } catch (_) {}
  }

  Future<void> _deleteUnsavedBackup(String workspacePath) async {
    final loc = _locationOf(workspacePath);
    if (loc == null) return;
    try {
      await CodingUnsavedBackup.delete(
        workspaceRoot: loc.rootPath,
        innerRelative: loc.innerRelative,
      );
    } catch (_) {}
  }

  Future<void> _onUnsavedBackupTick(
    CodingAssistUnsavedBackupTick event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (!state.openTabs.any((tab) => tab.dirty)) {
      _stopUnsavedBackupTimer();
      return;
    }
    await _writeUnsavedBackups();
  }

  Future<void> _onDiscardUnsavedBackups(
    CodingAssistDiscardUnsavedBackupsRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    try {
      _suppressUnsavedBackup = true;
      _stopUnsavedBackupTimer();
      for (final tab in state.openTabs) {
        await _deleteUnsavedBackup(tab.relativePath);
      }
    } finally {
      if (!event.done.isCompleted) event.done.complete();
    }
  }

  /// ディスクと違う退避を未保存タブにする。同じ内容の退避は消す。
  Future<List<CodingOpenTab>> _restoredUnsavedTabs(
    List<CodingWorkspaceFolder> folders,
  ) async {
    final tabs = <CodingOpenTab>[];
    for (final folder in folders) {
      final hits = await CodingUnsavedBackup.list(folder.rootPath);
      for (final hit in hits) {
        if (tabs.length >= 20) return tabs;
        final original = File(p.join(folder.rootPath, hit.innerRelative));
        if (!await original.exists()) continue;
        final disk = await CodingTextFile.read(original);
        if (disk == hit.content) {
          await CodingUnsavedBackup.delete(
            workspaceRoot: folder.rootPath,
            innerRelative: hit.innerRelative,
          );
          continue;
        }
        final wsPath = folders.length > 1
            ? CodingWorkspaceSession.qualify(folders, folder, hit.innerRelative)
            : hit.innerRelative;
        tabs.add(
          CodingOpenTab(
            relativePath: wsPath,
            content: hit.content,
            dirty: true,
            flowDiagram: CodingFlowFile.isFlowPath(wsPath),
          ),
        );
      }
    }
    return tabs;
  }

  /// 複数フォルダで接頭辞が無いパスは、アンカーの中として解決する。
  ({CodingWorkspaceLocation location, String workspacePath})?
  _resolveWorkspaceFile(String workspacePath) {
    final normalized = workspacePath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return null;
    final direct = _locationOf(normalized);
    if (direct == null) return null;
    final folders = state.workspaceFolders;
    final path = folders.length > 1
        ? CodingWorkspaceSession.qualify(
            folders,
            direct.folder,
            direct.innerRelative,
          )
        : direct.innerRelative;
    return (location: direct, workspacePath: path);
  }

  CodingAssistState _withFolderIndex(
    CodingAssistState base,
    String rootPath,
    CodingWorkspaceIndex index,
  ) {
    final folders = [
      for (final folder in base.workspaceFolders)
        if (CodingWorkspaceSession.compareKey(folder.rootPath) ==
            CodingWorkspaceSession.compareKey(rootPath))
          folder.copyWith(index: index)
        else
          folder,
    ];
    final anchorHit =
        folders.isNotEmpty &&
        CodingWorkspaceSession.compareKey(folders.first.rootPath) ==
            CodingWorkspaceSession.compareKey(rootPath);
    return base.copyWith(
      workspaceFolders: folders.isEmpty ? base.workspaceFolders : folders,
      index: anchorHit || folders.isEmpty ? index : base.index,
    );
  }

  List<String> _qualifiedRelativeFiles() {
    final folders = state.workspaceFolders;
    if (folders.length <= 1) return state.index?.relativeFiles ?? const [];
    return [
      for (final folder in folders)
        for (final path in folder.index.relativeFiles)
          CodingWorkspaceSession.qualify(folders, folder, path),
    ];
  }

  List<String> _qualifiedRelativeDirectories() {
    final folders = state.workspaceFolders;
    if (folders.length <= 1) {
      return state.index?.relativeDirectories ?? const [];
    }
    return [
      for (final folder in folders)
        for (final path in folder.index.relativeDirectories)
          CodingWorkspaceSession.qualify(folders, folder, path),
    ];
  }

  Future<void> _onOpenFile(
    CodingAssistOpenFileRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final requested = event.relativePath.replaceAll('\\', '/');
    final resolved = _resolveWorkspaceFile(requested);
    if (resolved == null) {
      emit(state.copyWith(errorMessage: 'ファイルを開けません: $requested'));
      return;
    }
    final rel = resolved.workspacePath;
    final reveal = event.revealLine;
    final revealOffset = event.revealOffset;
    final revealLength = event.revealLength;
    final existing = state.openTabs.where((t) => t.relativePath == rel);
    if (existing.isNotEmpty) {
      emit(
        state.copyWith(
          activeTabPath: rel,
          revealLine: reveal,
          revealOffset: revealOffset,
          revealLength: revealLength,
          clearRevealLine: reveal == null,
        ),
      );
      return;
    }
    try {
      final file = File(resolved.location.absolute);
      if (!await file.exists()) {
        emit(state.copyWith(errorMessage: 'ファイルを開けません: $rel'));
        return;
      }
      if (codingIsPreviewImagePath(rel)) {
        emit(
          state.copyWith(
            openTabs: [
              ...state.openTabs,
              CodingOpenTab(relativePath: rel, content: '', imagePreview: true),
            ],
            activeTabPath: rel,
            clearRevealLine: true,
            bumpEditorBufferEpoch: true,
          ),
        );
        return;
      }
      final disk = await CodingTextFile.read(file);
      final backup = await CodingUnsavedBackup.read(
        workspaceRoot: resolved.location.rootPath,
        innerRelative: resolved.location.innerRelative,
      );
      var content = disk;
      var dirty = false;
      String? restoredMessage;
      if (backup != null && backup != disk) {
        content = backup;
        dirty = true;
        restoredMessage = '未保存のバックアップを復元しました: $rel';
      } else if (backup != null) {
        await CodingUnsavedBackup.delete(
          workspaceRoot: resolved.location.rootPath,
          innerRelative: resolved.location.innerRelative,
        );
      }
      emit(
        state.copyWith(
          openTabs: [
            ...state.openTabs,
            CodingOpenTab(
              relativePath: rel,
              content: content,
              dirty: dirty,
              flowDiagram: CodingFlowFile.isFlowPath(rel),
            ),
          ],
          activeTabPath: rel,
          revealLine: reveal,
          revealOffset: revealOffset,
          revealLength: revealLength,
          clearRevealLine: reveal == null,
          bumpEditorBufferEpoch: true,
          workspaceStatusMessage: restoredMessage,
        ),
      );
      if (dirty) _scheduleUnsavedBackup();
    } catch (e) {
      emit(state.copyWith(errorMessage: 'ファイルを開けません: $e'));
    }
  }

  Future<void> _onDroppedFiles(
    CodingAssistDroppedFilesRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (event.paths.isEmpty) return;
    final folders = state.workspaceFolders.isNotEmpty
        ? state.workspaceFolders
        : [
            if (state.workspaceRoot != null && state.index != null)
              CodingWorkspaceFolder(
                rootPath: state.workspaceRoot!,
                label: state.index!.rootLabel,
                index: state.index!,
                gitBranch: state.gitBranch,
              ),
          ];
    final nextTabs = [...state.openTabs];
    String? active = state.activeTabPath;
    var opened = 0;
    var skippedImages = 0;
    var skippedDirs = 0;
    var failed = 0;
    var dirtyOpened = false;

    for (final raw in event.paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final directory = Directory(trimmed);
      final file = File(trimmed);
      final isDirectory = await directory.exists();
      final exists = isDirectory || await file.exists();
      final plan = codingPlanDroppedFile(
        rawPath: trimmed,
        exists: exists,
        isDirectory: isDirectory,
        folders: folders,
      );
      switch (plan.kind) {
        case CodingDroppedFileKind.missing:
          failed++;
        case CodingDroppedFileKind.directory:
          skippedDirs++;
        case CodingDroppedFileKind.image:
          skippedImages++;
        case CodingDroppedFileKind.workspace:
          final workspacePath = plan.workspacePath;
          if (workspacePath == null) {
            failed++;
            break;
          }
          final resolved = _resolveWorkspaceFile(workspacePath);
          if (resolved == null) {
            failed++;
            break;
          }
          final rel = resolved.workspacePath;
          final already = nextTabs.where((t) => t.relativePath == rel);
          if (already.isNotEmpty) {
            active = rel;
            opened++;
            break;
          }
          try {
            final diskFile = File(resolved.location.absolute);
            final disk = await CodingTextFile.read(diskFile);
            final backup = await CodingUnsavedBackup.read(
              workspaceRoot: resolved.location.rootPath,
              innerRelative: resolved.location.innerRelative,
            );
            var content = disk;
            var dirty = false;
            if (backup != null && backup != disk) {
              content = backup;
              dirty = true;
              dirtyOpened = true;
            } else if (backup != null) {
              await CodingUnsavedBackup.delete(
                workspaceRoot: resolved.location.rootPath,
                innerRelative: resolved.location.innerRelative,
              );
            }
            nextTabs.add(
              CodingOpenTab(
                relativePath: rel,
                content: content,
                dirty: dirty,
                flowDiagram: CodingFlowFile.isFlowPath(rel),
              ),
            );
            active = rel;
            opened++;
          } catch (_) {
            failed++;
          }
        case CodingDroppedFileKind.external:
          final tabPath = plan.absolutePath;
          final already = nextTabs.where((t) => t.relativePath == tabPath);
          if (already.isNotEmpty) {
            active = tabPath;
            opened++;
            break;
          }
          try {
            final content = await CodingTextFile.read(File(plan.absolutePath));
            nextTabs.add(
              CodingOpenTab(
                relativePath: tabPath,
                content: content,
                flowDiagram: CodingFlowFile.isFlowPath(tabPath),
              ),
            );
            active = tabPath;
            opened++;
          } catch (_) {
            failed++;
          }
      }
    }

    if (opened == 0) {
      final reasons = <String>[
        if (skippedImages > 0) '画像はツリーから開いてください',
        if (skippedDirs > 0) 'フォルダはドロップできません',
        if (failed > 0) '開けないファイルがあります',
      ];
      emit(
        state.copyWith(
          errorMessage: reasons.isEmpty ? '開けるファイルがありません' : reasons.join('。'),
        ),
      );
      return;
    }

    final notes = <String>[
      'ドロップしたファイルを開きました',
      if (skippedImages > 0) '画像はツリーから開いてください',
      if (skippedDirs > 0) 'フォルダは対象外です',
      if (failed > 0) '一部のファイルは開けませんでした',
    ];
    emit(
      state.copyWith(
        openTabs: nextTabs,
        activeTabPath: active,
        clearRevealLine: true,
        bumpEditorBufferEpoch: true,
        workspaceStatusMessage: notes.join('。'),
        clearError: true,
      ),
    );
    if (dirtyOpened) _scheduleUnsavedBackup();
  }

  void _onRevealLineConsumed(
    CodingAssistRevealLineConsumed event,
    Emitter<CodingAssistState> emit,
  ) {
    if (state.revealLine == null) return;
    emit(state.copyWith(clearRevealLine: true));
  }

  void _onRevealInTree(
    CodingAssistRevealInTreeRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    final rel = event.relativePath.replaceAll('\\', '/').trim();
    if (rel.isEmpty) return;
    emit(state.copyWith(treeRevealPath: rel, activeTabPath: rel));
  }

  void _onRevealInTreeConsumed(
    CodingAssistRevealInTreeConsumed event,
    Emitter<CodingAssistState> emit,
  ) {
    if (state.treeRevealPath == null) return;
    emit(state.copyWith(clearTreeRevealPath: true));
  }

  Future<void> _onCloseTab(
    CodingAssistCloseTabRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final closing = state.openTabs
        .where((t) => t.relativePath == event.relativePath)
        .firstOrNull;
    if (closing != null && closing.dirty) {
      await _writeUnsavedBackup(closing.relativePath, closing.content);
    }
    final next = state.openTabs
        .where((t) => t.relativePath != event.relativePath)
        .toList();
    String? active = state.activeTabPath;
    if (active == event.relativePath) {
      active = next.isEmpty ? null : next.last.relativePath;
    }
    emit(
      state.copyWith(
        openTabs: next,
        activeTabPath: active,
        clearActiveTab: active == null,
      ),
    );
    _syncUnsavedBackupTimer();
  }

  void _onSelectTab(
    CodingAssistSelectTabRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(state.copyWith(activeTabPath: event.relativePath));
  }

  void _onTabContentChanged(
    CodingAssistTabContentChanged event,
    Emitter<CodingAssistState> emit,
  ) {
    final current = _tabByPath(event.relativePath);
    if (current?.imagePreview == true) return;
    final next = [
      for (final t in state.openTabs)
        if (t.relativePath == event.relativePath)
          t.copyWith(content: event.content, dirty: true)
        else
          t,
    ];
    emit(
      state.copyWith(
        openTabs: next,
        novelKeywordsContent: _isNovelKeywordsPath(event.relativePath)
            ? event.content
            : null,
      ),
    );
    _syncUnsavedBackupTimer();
  }

  Future<void> _onSaveTab(
    CodingAssistSaveTabRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final tab = state.openTabs
        .where((t) => t.relativePath == event.relativePath)
        .firstOrNull;
    if (tab == null) return;
    if (tab.imagePreview) return;
    if (!codingIsExternalTabPath(tab.relativePath) &&
        state.workspaceRoot == null) {
      return;
    }
    try {
      final file = _fileAt(tab.relativePath);
      if (file == null) {
        emit(state.copyWith(errorMessage: '保存できません: ${tab.relativePath}'));
        return;
      }
      await file.writeAsString(tab.content);
      await _deleteUnsavedBackup(tab.relativePath);
      final next = [
        for (final t in state.openTabs)
          if (t.relativePath == tab.relativePath)
            t.copyWith(dirty: false)
          else
            t,
      ];
      emit(
        state.copyWith(
          openTabs: next,
          workspaceStatusMessage: '保存しました',
          novelKeywordsContent: _isNovelKeywordsPath(tab.relativePath)
              ? tab.content
              : null,
        ),
      );
      _syncUnsavedBackupTimer();
    } catch (e) {
      emit(state.copyWith(errorMessage: '保存失敗: $e'));
    }
  }

  void _onAppendDraft(
    CodingAssistAppendDraftRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    final chunk = event.text.trimRight();
    if (chunk.isEmpty) return;
    final current = state.draft;
    final next = current.trimRight().isEmpty
        ? chunk
        : '${current.trimRight()}\n\n$chunk';
    emit(
      state.copyWith(
        draft: next,
        bumpDraftEpoch: true,
        agentStatusMessage: 'Agent 入力へ貼り付けました',
      ),
    );
  }

  void _onSyncTabContents(
    CodingAssistSyncTabContentsRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    if (event.contentsByRelativePath.isEmpty) return;
    final next = [
      for (final t in state.openTabs)
        if (event.contentsByRelativePath.containsKey(t.relativePath))
          t.copyWith(
            content: event.contentsByRelativePath[t.relativePath]!,
            dirty: false,
          )
        else
          t,
    ];
    emit(
      state.copyWith(
        openTabs: next,
        workspaceStatusMessage: '置換結果をタブに反映しました',
        bumpEditorBufferEpoch: true,
      ),
    );
  }

  void _onDraftChanged(
    CodingAssistDraftChanged event,
    Emitter<CodingAssistState> emit,
  ) {
    final used = _estimateUsedTokens(draft: event.value);
    var warn = _warningFor(used);
    if (state.thread?.compactedSummary != null &&
        warn != CodingContextWarningLevel.block) {
      warn = CodingContextWarningLevel.compacted;
    }
    emit(
      state.copyWith(draft: event.value, usedTokens: used, warningLevel: warn),
    );
  }

  void _onStop(
    CodingAssistStopRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    _cancelRequested = true;
    emit(state.copyWith(agentStatusMessage: '停止を要求しました…'));
  }

  Future<void> _onSend(
    CodingAssistSendRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final rawDraft = state.draft.trim();
    final wantsVerify = state.appliedPromptActions.contains(
      CodingPromptAction.runFlutterVerify,
    );
    final wantsWireframe = state.appliedPromptActions.contains(
      CodingPromptAction.wireframeUi,
    );
    final wantsNovel = state.appliedPromptActions.any(
      (action) => action.isNovelAssist,
    );
    final hasNovelTarget =
        state.attachedOpenFiles.isNotEmpty || state.attachedSelection != null;
    if (wantsNovel && !hasNovelTarget) {
      emit(state.copyWith(errorMessage: '対象ファイルを取り込んでください'));
      return;
    }
    if (rawDraft.isEmpty &&
        !state.hasPromptAttachments &&
        !wantsVerify &&
        !wantsWireframe &&
        !wantsNovel) {
      return;
    }
    if (state.appliedPromptActions.contains(CodingPromptAction.errorAnalyze) &&
        rawDraft.isEmpty) {
      emit(state.copyWith(errorMessage: 'エラーを貼り付けてください'));
      return;
    }
    if (state.appliedPromptActions.contains(CodingPromptAction.wireframeUi)) {
      await _sendWireframe(emit);
      return;
    }
    final requestText = rawDraft.isEmpty && state.pendingImagePaths.isNotEmpty
        ? '添付した画像を見て答えてください。'
        : state.draft.trim();
    final fixedPrompts = List<CodingPromptAction>.from(
      state.appliedPromptActions,
    );
    var text = _composeUserTextWithAttachments(
      codingAssistApplyPromptActions(
        requestText,
        fixedPrompts,
        omitReadFile: state.localLlm.codingAutoOmitsReadFile,
        kind: state.index?.kind ?? CodingWorkspaceKind.generic,
        workspaceRoot: state.workspaceRoot,
      ),
    );
    if (text.trim().isEmpty && state.pendingImagePaths.isNotEmpty) {
      text = requestText;
    }
    if (text.trim().isEmpty) return;
    _discardUnprocessedCards(emit);
    _resetFlutterVerifyCycle();
    _armFlutterVerifyIfMarked(text);
    _armDocumentOnlyTurn(actions: fixedPrompts, text: text);
    _reproposedCounts.clear();
    _precheckRetriedPaths.clear();
    _queuedRepropose.clear();
    await _runAgentTurn(
      emit,
      userText: text,
      clearDraft: true,
      honorEditLastUser: true,
      fixedPrompts: fixedPrompts,
      requestText: requestText,
      recordComposerAttachments: true,
    );
  }

  // --- 罫線でUIを考える（S16 設計「罫線UI」） --------------------------------

  /// 人の送信で Agent の作業が始まるとき、処理前のカードをすべて捨てる。
  /// 対象は未処理の差分カードと画面設計カード。段階保存（staged）は残す。
  void _discardUnprocessedCards(Emitter<CodingAssistState> emit) {
    final patches = state.pendingPatches
        .where((patch) => patch.status != CodingPatchStatus.pending)
        .toList();
    final cards = state.screenDesignCards
        .where(
          (card) =>
              card.status == CodingScreenDesignCardStatus.saved ||
              card.status == CodingScreenDesignCardStatus.saving,
        )
        .toList();
    final droppedPatches = state.pendingPatches.length - patches.length;
    final droppedCards = state.screenDesignCards.length - cards.length;
    if (droppedPatches == 0 && droppedCards == 0) return;
    final thread = state.thread;
    emit(
      state.copyWith(
        pendingPatches: patches,
        screenDesignCards: cards,
        thread: thread?.copyWith(
          pendingPatches: patches
              .where((patch) => patch.status != CodingPatchStatus.rejected)
              .toList(),
        ),
      ),
    );
  }

  Future<void> _onScreenDesignAnswered(
    CodingAssistScreenDesignAnswered event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.screenDesignQuestion == null) return;
    emit(state.copyWith(clearScreenDesignQuestion: true));
    if (event.cancel) return;
    final id = event.modifyScreenId;
    await _sendWireframe(emit, answer: (isNew: id == null, screenId: id));
  }

  Future<void> _onScreenDesignDismissed(
    CodingAssistScreenDesignDismissed event,
    Emitter<CodingAssistState> emit,
  ) async {
    emit(
      state.copyWith(
        screenDesignCards: [
          for (final card in state.screenDesignCards)
            if (card.id != event.cardId ||
                card.status == CodingScreenDesignCardStatus.saving)
              card,
        ],
      ),
    );
  }

  /// 送信前の準備（ID・新規か修正か・前提ブロック）をして、下絵のターンを回す。
  ///
  /// [bodyOverride] は再実行用（添付は戻さず、本文だけで組み直す）。
  Future<void> _sendWireframe(
    Emitter<CodingAssistState> emit, {
    ({bool isNew, String? screenId})? answer,
    String? bodyOverride,
    bool rerun = false,
  }) async {
    final root = state.workspaceRoot;
    if (root == null || state.thread == null) return;
    if (state.isGenerating) return;
    final body = (bodyOverride ?? state.draft).trim();
    if (body.isEmpty && !state.hasPromptAttachments) {
      emit(
        state.copyWith(
          errorMessage: '画面の説明か、罫線の下絵を入力してください（例: ログイン画面。ID・パスワード・ログインボタン）',
        ),
      );
      return;
    }
    final store = CodingScreenDesignStore(root);
    final snap = await store.load();
    if (emit.isDone) return;

    var isNew = true;
    String? targetId;
    if (answer != null) {
      isNew = answer.isNew;
      targetId = answer.screenId;
    } else {
      final resolution = codingResolveScreenTarget(
        body: body,
        screens: snap.screens,
      );
      switch (resolution.kind) {
        case CodingScreenResolutionKind.createNew:
          break;
        case CodingScreenResolutionKind.modify:
          isNew = false;
          targetId = resolution.screenId;
        case CodingScreenResolutionKind.confirm:
        case CodingScreenResolutionKind.ask:
          final ids = resolution.candidateIds.isEmpty
              ? (resolution.screenId == null
                    ? const <String>[]
                    : [resolution.screenId!])
              : resolution.candidateIds;
          final candidates = ids.isEmpty
              ? snap.screens
              : [
                  for (final screen in snap.screens)
                    if (ids.contains(screen.id)) screen,
                ];
          emit(
            state.copyWith(
              screenDesignQuestion: CodingScreenDesignQuestion(
                confirm: resolution.kind == CodingScreenResolutionKind.confirm,
                candidates: candidates.isEmpty ? snap.screens : candidates,
                nextId: snap.nextId,
                reason: resolution.reason,
              ),
              clearError: true,
            ),
          );
          return;
      }
    }

    String id;
    CodingScreenEntry? entry;
    if (isNew) {
      final next = snap.nextId;
      if (next == null) {
        emit(
          state.copyWith(
            errorMessage: '画面IDが上限（S$codingScreenIdMax）です。画面設計を整理してください',
          ),
        );
        return;
      }
      id = next;
    } else {
      id = targetId ?? '';
      entry = snap.screens.where((s) => s.id == id).firstOrNull;
      if (entry == null) {
        emit(state.copyWith(errorMessage: '$id は画面一覧にありません'));
        return;
      }
    }
    String? designFile;
    String? targetBody;
    if (entry != null) {
      designFile = await store.designFileFor(
        id: id,
        name: entry.name,
        entry: entry,
      );
      targetBody = await store.readDesign(designFile);
      if (emit.isDone) return;
    }
    final context = codingBuildScreenDesignContext(
      id: id,
      listText: snap.listBroken ? null : snap.listText,
      targetFileName: designFile,
      targetBody: targetBody,
    );
    final fixedPrompts = [CodingPromptAction.wireframeUi];
    final applied = codingAssistApplyPromptActions(
      bodyOverride ?? state.draft,
      fixedPrompts,
      omitReadFile: state.localLlm.codingAutoOmitsReadFile,
      kind: state.index?.kind ?? CodingWorkspaceKind.generic,
    );
    final composed = rerun ? applied : _composeUserTextWithAttachments(applied);
    final label = CodingHistoryChip(
      kind: CodingHistoryChipKind.screenDesign,
      label: codingScreenDesignLabel(id: id, name: entry?.name, isNew: isNew),
      path: id,
    );
    _discardUnprocessedCards(emit);
    await _runWireframeTurn(
      emit,
      userText: '$context\n\n$composed',
      requestText: body,
      chips: [label, if (!rerun) ..._historyChipsFromState()],
      screenId: id,
      isNew: isNew,
      knownName: entry?.name,
      designFile: designFile,
      rerun: rerun,
    );
  }

  Future<void> _rerunWireframe(
    CodingChatMessage message,
    Emitter<CodingAssistState> emit,
  ) async {
    CodingHistoryChip? chip;
    for (final c in message.historyChips) {
      if (c.kind == CodingHistoryChipKind.screenDesign) chip = c;
    }
    final parsed = chip == null
        ? null
        : codingParseScreenDesignLabel(chip.label);
    emit(
      state.copyWith(
        draft: '',
        bumpDraftEpoch: true,
        isEditingLastUser: true,
        clearAttachedSelection: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
        agentStatusMessage: '直近のメッセージを再実行中…',
        clearError: true,
      ),
    );
    await _sendWireframe(
      emit,
      bodyOverride: message.requestText ?? '',
      answer: parsed == null
          ? null
          : (isNew: parsed.isNew, screenId: parsed.isNew ? null : parsed.id),
      rerun: true,
    );
    // 準備で止まったとき、編集モードのまま残さない。
    if (!state.isGenerating && state.isEditingLastUser) {
      emit(state.copyWith(isEditingLastUser: false));
    }
  }

  /// 下絵を 1 回（足りなければ書き直し 1 回）だけ呼び、保存カードを作る。
  /// ツールも Patch も使わない。
  Future<void> _runWireframeTurn(
    Emitter<CodingAssistState> emit, {
    required String userText,
    required String requestText,
    required List<CodingHistoryChip> chips,
    required String screenId,
    required bool isNew,
    required String? knownName,
    required String? designFile,
    required bool rerun,
  }) async {
    final root = state.workspaceRoot;
    final thread = state.thread;
    if (userText.trim().isEmpty || root == null || thread == null) return;
    if (!state.isAgentLlmUsable) {
      emit(state.copyWith(errorMessage: 'コーディング用 LLM が利用できません'));
      return;
    }
    if (state.isGenerating) return;
    if (_autoSleepDeadlineReached) return;
    _cancelRequested = false;
    final trackAutoSleep = _autoCycleDepth == 0;
    _autoCycleDepth++;
    var autoSleepLatched = false;
    try {
      var baseMessages = thread.messages;
      var pending = List<CodingProposedPatch>.from(state.pendingPatches);
      var workingThread = thread;
      if (state.isEditingLastUser) {
        final cut = state.lastUserMessageIndex;
        if (cut != null) {
          baseMessages = baseMessages.sublist(0, cut);
          pending = const [];
          if (cut < thread.compactedUpToExclusive) {
            workingThread = thread.copyWith(clearCompacted: true);
          }
        }
      }
      final request = requestText.trim();
      final userMsg = CodingChatMessage(
        role: CodingMessageRole.user,
        content: userText,
        at: DateTime.now(),
        fixedPrompts: const [CodingPromptAction.wireframeUi],
        requestText: request.isEmpty ? null : request,
        historyChips: chips,
        imagePaths: List<String>.from(state.pendingImagePaths),
      );
      var messages = [...baseMessages, userMsg];
      var title = thread.title;
      if (CodingThread.isPlaceholderTitle(title)) {
        final source = request.isNotEmpty ? request : '画面設計 $screenId';
        title = source.length > 40 ? '${source.substring(0, 40)}…' : source;
      }
      var current = workingThread.copyWith(
        title: title,
        messages: messages,
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      var used = _estimateUsedTokens(
        messages: messages,
        draft: '',
        thread: current,
        clearAttached: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
      );
      var warn = _warningFor(used);
      if (current.compactedSummary != null &&
          warn != CodingContextWarningLevel.block) {
        warn = CodingContextWarningLevel.compacted;
      }
      current = current.copyWith(contextWarningLevel: warn);
      if (warn == CodingContextWarningLevel.block) {
        emit(
          state.copyWith(
            thread: current,
            usedTokens: used,
            warningLevel: warn,
            isEditingLastUser: false,
            errorMessage: 'コンテキスト上限のため送信できません。「圧縮」を試すか、新規会話を始めてください。',
          ),
        );
        return;
      }
      if (trackAutoSleep) {
        autoSleepLatched = _beginAutoSleepCycle(emit);
      }
      emit(
        state.copyWith(
          thread: current,
          draft: '',
          bumpDraftEpoch: true,
          clearAppliedPromptActions: true,
          isGenerating: true,
          agentProgress: _progress(CodingAgentPhase.generate),
          isEditingLastUser: false,
          streamingText: '',
          clearGenerationTrace: true,
          pendingPatches: pending,
          clearError: true,
          clearAttachedSelection: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
          clearPendingImages: true,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage: '下絵を考え中…',
        ),
      );

      try {
        final settings = state.agentChatSettings(
          strataModelId: _strataServerLauncher.resolvedModelId,
        );
        final system =
            '${_systemPromptFor(root)}\n\n$codingWireframeSystemSuffix';
        String? adopted;
        var attempt = 1;
        while (true) {
          final reply = await _requestAgentReply(
            emit,
            messages: messages,
            thread: current,
            systemPrompt: system,
            settings: settings,
            symbolToolsReady: false,
            emptyMessage: '下絵の応答が空でした',
          );
          if (reply == null) return;
          final complete = codingScreenDesignReplyIsComplete(
            reply,
            strict: attempt == 1,
          );
          messages = [
            ...messages,
            CodingChatMessage(
              role: CodingMessageRole.assistant,
              content: codingScreenDesignDisplayText(reply),
              at: DateTime.now(),
              llmContent: reply,
            ),
          ];
          current = current.copyWith(
            messages: messages,
            updatedAt: DateTime.now(),
          );
          emit(
            state.copyWith(
              thread: current,
              streamingText: '',
              generationTrace: _appendGenerationTrace(
                state.generationTrace,
                reply,
              ),
              agentStatusMessage: complete
                  ? '応答完了'
                  : (attempt == 1 ? '形が足りないため、書き直しを依頼します…' : '応答完了'),
            ),
          );
          if (complete) {
            adopted = reply;
            break;
          }
          if (attempt >= 2) break;
          attempt = 2;
          messages = [
            ...messages,
            CodingChatMessage(
              role: CodingMessageRole.user,
              content: codingScreenDesignRewritePrompt,
              at: DateTime.now(),
            ),
          ];
          current = current.copyWith(messages: messages);
          emit(state.copyWith(thread: current, streamingText: ''));
        }

        CodingScreenDesignCard? card;
        var autoSaveDesign = false;
        if (adopted != null) {
          card = await _buildScreenDesignCard(
            root: root,
            reply: adopted,
            screenId: screenId,
            isNew: isNew,
            knownName: knownName,
            designFile: designFile,
          );
        }
        if (card != null) {
          autoSaveDesign = state.localLlm.codingAutoApplyPatches;
          try {
            autoSaveDesign = (await _getConnectionSettings())
                .localLlm
                .codingAutoApplyPatches;
          } catch (_) {}
          final hideCard =
              autoSaveDesign && !card.listBroken && !_cancelRequested;
          if (hideCard) {
            card = card.copyWith(omitCard: true);
          }
          emit(
            state.copyWith(
              screenDesignCards: [...state.screenDesignCards, card],
              agentStatusMessage: hideCard ? '画面設計を自動保存します' : '画面設計の保存を提案しました',
            ),
          );
        }

        final finalUsed = _estimateUsedTokens(
          messages: current.messages,
          draft: '',
          thread: current,
        );
        var finalWarn = _warningFor(finalUsed);
        if (current.compactedSummary != null &&
            finalWarn != CodingContextWarningLevel.block) {
          finalWarn = CodingContextWarningLevel.compacted;
        }
        current = current.copyWith(contextWarningLevel: finalWarn);
        await _repository.saveThread(current);
        final summaries = await _repository.listSummaries();
        emit(
          state.copyWith(
            isGenerating: false,
            streamingText: '',
            thread: current,
            threadSummaries: summaries,
            usedTokens: finalUsed,
            warningLevel: finalWarn,
            agentStatusMessage: _cancelRequested
                ? '停止しました'
                : (adopted == null ? '下絵の形を読めませんでした（保存カードなし）' : '完了'),
          ),
        );
        if (card != null &&
            !_cancelRequested &&
            autoSaveDesign &&
            !card.listBroken) {
          await _saveScreenDesignCard(card.id, emit, auto: true);
        }
      } catch (e) {
        emit(
          state.copyWith(
            isGenerating: false,
            streamingText: '',
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '（エラー: $e）',
            ),
            agentStatusMessage: '生成失敗',
            errorMessage: '生成失敗: $e',
          ),
        );
      }
    } finally {
      _resetStreamGuard();
      _autoCycleDepth--;
      if (trackAutoSleep && autoSleepLatched) {
        await _finishAutoSleepCycle(emit);
      }
    }
  }

  /// 応答から保存カードを作る。ID は常にアプリの値で置き換える。
  Future<CodingScreenDesignCard?> _buildScreenDesignCard({
    required String root,
    required String reply,
    required String screenId,
    required bool isNew,
    required String? knownName,
    required String? designFile,
  }) async {
    final draft = codingParseScreenDesignReply(reply);
    if (draft == null) return null;
    final store = CodingScreenDesignStore(root);
    final snap = await store.load();
    final rawName = codingSanitizeScreenName(draft.name);
    final name = rawName.isNotEmpty
        ? rawName
        : (knownName == null || knownName.isEmpty ? '画面' : knownName);
    final role = codingSanitizeScreenRole(
      draft.role.isNotEmpty ? draft.role : draft.purpose,
    );
    final file = isNew
        ? codingScreenDesignFileName(screenId, name)
        : (designFile ?? codingScreenDesignFileName(screenId, name));
    final transitions = draft.transitionsNone
        ? const <CodingScreenTransition>[]
        : draft.transitions;
    final update = codingUpdateScreenList(
      currentText: snap.listText,
      id: screenId,
      name: name,
      role: role,
      designFile: file,
      transitions: transitions,
      rebuild: snap.listBroken,
      fallbackScreens: snap.screens,
    );
    return CodingScreenDesignCard(
      id: const Uuid().v4(),
      screenId: screenId,
      screenName: name,
      role: role,
      isNew: isNew,
      designFile: file,
      fileContent: codingBuildScreenDesignFile(
        id: screenId,
        name: name,
        role: role,
        draft: draft,
      ),
      draft: draft,
      changes: update.changes,
      warnings: [...draft.warnings, ...update.warnings],
      listBroken: snap.listBroken,
    );
  }

  Future<void> _onScreenDesignSave(
    CodingAssistScreenDesignSaveRequested event,
    Emitter<CodingAssistState> emit,
  ) =>
      _saveScreenDesignCard(event.cardId, emit, rebuildList: event.rebuildList);

  void _setScreenDesignCard(
    Emitter<CodingAssistState> emit,
    CodingScreenDesignCard card,
  ) {
    emit(
      state.copyWith(
        screenDesignCards: [
          for (final c in state.screenDesignCards)
            if (c.id == card.id) card else c,
        ],
      ),
    );
  }

  Future<void> _saveScreenDesignCard(
    String cardId,
    Emitter<CodingAssistState> emit, {
    bool rebuildList = false,
    bool auto = false,
  }) async {
    final root = state.workspaceRoot;
    final card = state.screenDesignCards
        .where((c) => c.id == cardId)
        .firstOrNull;
    if (root == null || card == null) return;
    if (card.status == CodingScreenDesignCardStatus.saving ||
        card.status == CodingScreenDesignCardStatus.saved) {
      return;
    }
    _setScreenDesignCard(
      emit,
      card.copyWith(
        status: CodingScreenDesignCardStatus.saving,
        clearError: true,
      ),
    );
    final store = CodingScreenDesignStore(root);
    final foldersNow = state.workspaceFolders;
    String? anchorInner(String workspacePath) {
      final normalized = workspacePath.replaceAll('\\', '/');
      if (foldersNow.length <= 1) return normalized;
      final located = CodingWorkspaceSession.locate(
        folders: foldersNow,
        workspacePath: normalized,
      );
      if (located == null) return null;
      if (CodingWorkspaceSession.compareKey(located.rootPath) !=
          CodingWorkspaceSession.compareKey(root)) {
        return null;
      }
      return located.innerRelative;
    }

    final result = await store.save(
      CodingScreenDesignSaveRequest(
        id: card.screenId,
        isNew: card.isNew,
        name: card.screenName,
        role: card.role,
        designFile: card.designFile,
        fileContent: card.fileContent,
        transitions: card.draft.transitionsNone
            ? const []
            : card.draft.transitions,
        rebuildList: rebuildList,
        unsavedPaths: {
          for (final tab in state.openTabs)
            if (tab.dirty)
              if (anchorInner(tab.relativePath) case final inner?)
                if (inner.isNotEmpty) inner,
        },
      ),
    );
    if (emit.isDone) return;
    final latest =
        state.screenDesignCards.where((c) => c.id == cardId).firstOrNull ??
        card;
    if (!result.ok) {
      _setScreenDesignCard(
        emit,
        latest.copyWith(
          status: CodingScreenDesignCardStatus.error,
          errorMessage: result.error ?? '保存できませんでした',
          needsListRebuild: result.needsListRebuild,
          omitCard: false,
        ),
      );
      return;
    }

    // 保存したファイルを索引へ入れ、画面ファイルはタブで開く。
    try {
      var index = await _scanWorkspace(root);
      for (final rel in result.savedPaths) {
        index = _ensureIndexedFile(index, rel);
      }
      final withIndex = _withFolderIndex(state, root, index);
      final folders = withIndex.workspaceFolders;
      String ws(String rel) {
        final normalized = rel.replaceAll('\\', '/');
        if (folders.length <= 1) return normalized;
        return CodingWorkspaceSession.qualify(
          folders,
          folders.first,
          normalized,
        );
      }

      var tabs = state.openTabs;
      final designRel = ws(card.relativePath);
      for (final rel in result.savedPaths) {
        final text = await File(
          p.joinAll([root, ...rel.split('/')]),
        ).readAsString();
        final path = ws(rel);
        await _deleteUnsavedBackup(path);
        final open = tabs.any(
          (t) => t.relativePath.replaceAll('\\', '/') == path,
        );
        if (open) {
          tabs = [
            for (final t in tabs)
              if (t.relativePath.replaceAll('\\', '/') == path)
                t.copyWith(content: text, dirty: false)
              else
                t,
          ];
        } else if (rel == card.relativePath) {
          tabs = [...tabs, CodingOpenTab(relativePath: path, content: text)];
        }
      }
      emit(
        withIndex.copyWith(
          openTabs: tabs,
          activeTabPath: designRel,
          bumpEditorBufferEpoch: true,
        ),
      );
      _syncUnsavedBackupTimer();
    } catch (_) {
      // 保存は済んでいる。表示の更新だけ失敗した。
    }

    if (auto) {
      final cards = [
        for (final c in state.screenDesignCards)
          if (c.id != cardId) c,
      ];
      final thread = state.thread;
      if (thread != null) {
        final note = CodingChatMessage(
          role: CodingMessageRole.assistant,
          content:
              '画面設計を保存しました: ${card.relativePath}'
              '（${card.kindLabel}・画面一覧.md も更新）',
          at: DateTime.now(),
        );
        final updated = thread.copyWith(
          messages: [...thread.messages, note],
          updatedAt: DateTime.now(),
        );
        await _repository.saveThread(updated);
        if (!emit.isDone) {
          emit(
            state.copyWith(
              thread: updated,
              screenDesignCards: cards,
              agentStatusMessage: '画面設計を保存しました',
            ),
          );
        }
      } else if (!emit.isDone) {
        emit(
          state.copyWith(
            screenDesignCards: cards,
            agentStatusMessage: '画面設計を保存しました',
          ),
        );
      }
    } else {
      _setScreenDesignCard(
        emit,
        latest.copyWith(
          status: CodingScreenDesignCardStatus.saved,
          clearError: true,
          needsListRebuild: false,
          changes: result.changes.isEmpty ? null : result.changes,
          warnings: result.warnings.isEmpty ? null : result.warnings,
        ),
      );
      emit(state.copyWith(agentStatusMessage: '画面設計を保存しました'));
    }
  }

  Future<void> _onTaskEvaluate(
    CodingAssistTaskEvaluateRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null || state.isGenerating || state.isLlmBusy) return;
    if (!state.isAgentLlmUsable) {
      emit(state.copyWith(errorMessage: 'コーディング用 LLM が利用できません'));
      return;
    }
    final source = codingTaskEvaluationSource(state.messages);
    if (source == null) {
      emit(state.copyWith(errorMessage: '評価するタスク分解がありません'));
      return;
    }
    final cap = state.harness.openFileMaxChars;
    final instruction = codingAssistTaskEvaluatePrompt(source.tasks);
    final text = [
      for (final file in source.files) file.toPromptBlock(maxChars: cap),
      instruction,
    ].join('\n\n');
    final chips = [
      for (final file in source.files)
        CodingHistoryChip(
          kind: CodingHistoryChipKind.file,
          label: file.relativePath,
          path: file.relativePath,
        ),
    ];
    _resetFlutterVerifyCycle();
    final thread = CodingThread(
      id: const Uuid().v4(),
      title: CodingThread.placeholderTitle,
      workspaceRootPath: root,
      messages: const [],
      updatedAt: DateTime.now(),
    );
    emit(
      state.copyWith(
        thread: thread,
        pendingPatches: const [],
        screenDesignCards: const [],
        clearScreenDesignQuestion: true,
        draft: '',
        bumpDraftEpoch: true,
        streamingText: '',
        isEditingLastUser: false,
        clearAttachedSelection: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
        clearAppliedPromptActions: true,
        usedTokens: _estimateUsedTokens(
          messages: const [],
          draft: '',
          clearAttached: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
        ),
        warningLevel: CodingContextWarningLevel.none,
        agentStatusMessage: 'タスク評価の会話を作成しました',
        clearError: true,
      ),
    );
    _reproposedCounts.clear();
    _precheckRetriedPaths.clear();
    _queuedRepropose.clear();
    await _runAgentTurn(
      emit,
      userText: text,
      clearDraft: true,
      honorEditLastUser: false,
      fixedPrompts: const [CodingPromptAction.taskEvaluate],
      requestText: source.tasks,
      historyChips: chips,
    );
  }

  Future<void> _onProgramAnalyze(
    CodingAssistProgramAnalyzeRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final prompt = event.prompt.trim();
    if (prompt.isEmpty) return;

    var files = List<CodingAttachedOpenFile>.from(state.attachedOpenFiles);
    if (files.isEmpty) {
      final fallback = event.fallbackActiveFile;
      if (fallback == null || fallback.relativePath.trim().isEmpty) {
        emit(
          state.copyWith(
            errorMessage: '分析するファイルがありません。ファイルを取り込むか、エディタでファイルを開いてください',
          ),
        );
        return;
      }
      final rel = fallback.relativePath.replaceAll('\\', '/');
      final cap = state.harness.openFileMaxChars;
      final content = fallback.content.length > cap
          ? fallback.content.substring(0, cap)
          : fallback.content;
      files = [CodingAttachedOpenFile(relativePath: rel, content: content)];
      emit(
        state.copyWith(
          attachedOpenFiles: files,
          usedTokens: _estimateUsedTokens(attachedOpenFiles: files),
          agentStatusMessage: '取り込み中: 1 件（分析用）',
          clearError: true,
        ),
      );
    }

    final parts = <String>[
      for (final f in files)
        f.toPromptBlock(maxChars: state.harness.openFileMaxChars),
      if (state.attachedSelection != null)
        state.attachedSelection!.toPromptBlock(),
      for (final folder in state.attachedFolderStructures)
        folder.toPromptBlock(),
      prompt,
    ];
    final text = parts.join('\n\n');
    _resetFlutterVerifyCycle();
    _reproposedCounts.clear();
    _precheckRetriedPaths.clear();
    _queuedRepropose.clear();
    await _runAgentTurn(
      emit,
      userText: text,
      clearDraft: true,
      honorEditLastUser: true,
      requestText: prompt,
      recordComposerAttachments: true,
    );
  }

  Future<void> _onReproposePatch(
    CodingAssistReproposePatchRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch == null) return;
    // 手動再提案はガードを解除して再実行可
    _reproposedCounts.remove(patch.relativePath.replaceAll('\\', '/'));
    // 人が再提案した結果は、事前チェックで重ねて自動再提案しない。
    _precheckRetriedPaths.add(patch.relativePath.replaceAll('\\', '/'));
    if (!patch.isAddFile) {
      final current = await _loadCurrentFileText(patch.relativePath);
      final failure = CodingPatchApplier.diagnoseFailure(
        baseContent: current,
        patch: patch,
      );
      if (failure != null) _reproposeFailures[patch.id] = failure;
    }
    await _startReproposeFromCurrent(emit, [patch]);
  }

  Future<void> _onAddFileConflictChoice(
    CodingAssistAddFileConflictChoiceRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch == null || !patch.isAddFile) return;
    final rel = patch.relativePath.replaceAll('\\', '/');
    _reproposedCounts.remove(rel);
    final kind = switch (event.choice) {
      CodingAddFileConflictChoice.reviseExisting =>
        _CodingReproposeKind.addReviseExisting,
      CodingAddFileConflictChoice.chooseNewPath =>
        _CodingReproposeKind.addChooseNewPath,
    };
    await _startReproposeFromCurrent(
      emit,
      [patch],
      kindsById: {patch.id: kind},
    );
  }

  String _normalizeWorkspacePath(String raw) {
    final folders = state.workspaceFolders;
    if (folders.length > 1) {
      return CodingWorkspaceSession.canonicalize(raw: raw, folders: folders);
    }
    final root = state.workspaceRoot;
    if (root == null || root.isEmpty) {
      return raw.replaceAll('\\', '/').trim();
    }
    final index = state.index;
    return CodingPathResolver.normalizeInput(
      raw,
      rootPath: root,
      rootLabel: index?.rootLabel ?? p.basename(root),
      indexedFiles: index?.relativeFiles ?? const [],
      indexedDirectories: index?.relativeDirectories ?? const [],
    );
  }

  String _reproposeAddPathGuidance(String relativePath) {
    if (relativePath.contains('/')) {
      return '未作成／空なので *** Add File: $relativePath と + 行のみで出し直すこと（文脈行不要）。';
    }
    final sample = CodingWorkspaceKindDetect.samplesFor(
      state.index?.kind ?? CodingWorkspaceKind.generic,
    ).addFile;
    return 'ファイル名だけなので作成できない。'
        '既存構成に合わせたディレクトリ付き相対パスの *** Add File で出し直すこと'
        '（例: $sample。この例をそのまま使わない。ファイル名だけは禁止）。';
  }

  /// 中身のある既存パスへの Add File は、作成の前に手段変更できるよう印を付ける。
  Future<List<CodingProposedPatch>> _markExistingAddFiles(
    List<CodingProposedPatch> patches,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return patches;
    final marked = <CodingProposedPatch>[];
    for (final patch in patches) {
      if (!patch.isAddFile ||
          patch.status != CodingPatchStatus.pending ||
          patch.errorMessage == codingAddFileExistsMessage) {
        marked.add(patch);
        continue;
      }
      final rel = _normalizeWorkspacePath(patch.relativePath);
      if (rel.isEmpty || !rel.contains('/')) {
        marked.add(patch);
        continue;
      }
      final open = state.openTabs
          .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
          .firstOrNull;
      final file = _fileAt(rel);
      final existing =
          open?.content ??
          (file != null && await file.exists()
              ? await CodingTextFile.read(file)
              : '');
      if (existing.trim().isEmpty) {
        marked.add(
          patch.relativePath == rel ? patch : patch.copyWith(relativePath: rel),
        );
        continue;
      }
      marked.add(
        patch.copyWith(
          relativePath: rel,
          errorMessage: codingAddFileExistsMessage,
        ),
      );
    }
    return marked;
  }

  /// 現状ファイルを正として Agent にパッチ再提案を依頼する。
  Future<void> _startReproposeFromCurrent(
    Emitter<CodingAssistState> emit,
    List<CodingProposedPatch> patches, {
    Map<String, _CodingReproposeKind>? kindsById,
  }) async {
    if (patches.isEmpty) return;
    if (kindsById != null) {
      _reproposeKinds.addAll(kindsById);
    }
    if (state.isGenerating) {
      for (final p in patches) {
        if (!_queuedRepropose.any((q) => q.id == p.id)) {
          _queuedRepropose.add(p);
        }
      }
      return;
    }
    final root = state.workspaceRoot;
    if (root == null) return;

    final blocks = <String>[];
    final dropIds = <String>{};
    final droppedConflicts = <String>[];
    var anyAddExists = false;
    var anyReviseExisting = false;
    var anyChooseNewPath = false;
    var anyEmptyTarget = false;
    var anyPrescribedAdd = false;
    var anyPrescribedUpdate = false;
    // 上限は「パスごとに1回の再提案」。同じパスの Patch が複数あっても1回と数え、
    // その回の指示にはすべて載せる（1本目だけが載り、残りが黙って落ちるのを防ぐ）。
    final decidedPaths = <String, bool>{};
    final shownCurrentPaths = <String>{};
    final limitIds = <String>{};
    for (final patch in patches) {
      final rel = patch.relativePath.replaceAll('\\', '/');
      var allowed = decidedPaths[rel];
      if (allowed == null) {
        final used = _reproposedCounts[rel] ?? 0;
        allowed = used < state.harness.maxAutoReproposals;
        if (allowed) _reproposedCounts[rel] = used + 1;
        decidedPaths[rel] = allowed;
      }
      if (!allowed) {
        limitIds.add(patch.id);
        _reproposeKinds.remove(patch.id);
        _reproposeFailures.remove(patch.id);
        continue;
      }
      dropIds.add(patch.id);
      final current = await _loadCurrentFileText(rel);
      final kind =
          _reproposeKinds[patch.id] ??
          (current.trim().isEmpty
              ? _CodingReproposeKind.addOrEmpty
              : _CodingReproposeKind.generic);
      CodingAddConflictPlan? plan;
      if (kind == _CodingReproposeKind.addExists) {
        anyAddExists = true;
        plan = codingPlanAddFileConflict(
          existingPath: rel,
          existingContent: current,
          proposedDiff: patch.rawDiff,
          destinationOccupied: _workspaceFileOccupied,
          destinationUnavailable: (path) {
            final key = path.replaceAll('\\', '/');
            return _verifyUnopenedPaths.contains(key) &&
                !_workspaceFileOccupied(key);
          },
        );
        if (plan.action == CodingAddConflictAction.drop) {
          droppedConflicts.add(rel);
          _reproposeKinds.remove(patch.id);
          continue;
        }
        if (plan.action == CodingAddConflictAction.addElsewhere) {
          anyPrescribedAdd = true;
        } else {
          anyPrescribedUpdate = true;
        }
      }
      if (kind == _CodingReproposeKind.addReviseExisting) {
        anyReviseExisting = true;
      }
      if (kind == _CodingReproposeKind.addChooseNewPath) {
        anyChooseNewPath = true;
      }
      if (kind == _CodingReproposeKind.addOrEmpty || current.trim().isEmpty) {
        anyEmptyTarget = true;
      }
      var blockPath = rel;
      var blockContent = current;
      if (plan != null && plan.path.isNotEmpty && plan.path != rel) {
        blockPath = plan.path;
        blockContent = plan.action == CodingAddConflictAction.addElsewhere
            ? ''
            : await _loadCurrentFileText(plan.path);
      }
      blocks.add(
        _buildReproposeBlock(
          relativePath: blockPath,
          currentContent: blockContent,
          failedDiff: patch.rawDiff,
          kind: kind,
          plan: plan,
          failure: _reproposeFailures[patch.id],
          showCurrent: shownCurrentPaths.add(blockPath),
        ),
      );
      _reproposeKinds.remove(patch.id);
      _reproposeFailures.remove(patch.id);
    }

    // 失敗した旧パッチは除去（新提案で置き換える）。出せない衝突も残さない。
    // 上限で再提案しないカードは、実際の動作どおりの理由に直して人へ残す。
    final pending = [
      for (final p in state.pendingPatches)
        if (!dropIds.contains(p.id))
          limitIds.contains(p.id)
              ? p.copyWith(
                  errorMessage: _reproposeLimitMessage,
                  omitCard: false,
                )
              : p,
    ];
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (blocks.isEmpty) {
      final note = droppedConflicts.isEmpty
          ? ''
          : '（対象が違うため再提案しません）\n${droppedConflicts.map((path) => '- $path').join('\n')}';
      if (!emit.isDone) {
        emit(
          state.copyWith(
            pendingPatches: pending,
            thread: thread,
            agentStatusMessage: droppedConflicts.isNotEmpty
                ? '対象が違うため再提案しません'
                : (limitIds.isNotEmpty
                      ? '自動再提案の上限に達しました（人の操作が必要）'
                      : state.agentStatusMessage),
            generationTrace: note.isEmpty
                ? state.generationTrace
                : _appendGenerationTrace(state.generationTrace, note),
            clearError: true,
          ),
        );
      }
      await _maybeContinueFlutterVerify(emit);
      return;
    }
    emit(
      state.copyWith(
        pendingPatches: pending,
        thread: thread,
        agentStatusMessage: '現状を正として再提案中…',
        clearError: true,
      ),
    );

    final prompt = StringBuffer();
    final addExistsOnly =
        anyAddExists &&
        !anyReviseExisting &&
        !anyChooseNewPath &&
        !anyEmptyTarget;
    final currentLine = state.localLlm.codingAutoOmitsReadFile
        ? '古い内容の推測禁止。下記現状の行をそのまま - に使う。read_file は出さない。'
        : '古い内容の推測禁止。下記現状の行をそのまま - に使う。';
    if (anyReviseExisting && !anyChooseNewPath && !anyAddExists) {
      prompt
        ..writeln('作成先にファイルが既にあります。上書きせず、現状を正として既存ファイルの修正案にしてください。')
        ..writeln(currentLine);
    } else if (anyChooseNewPath && !anyReviseExisting && !anyAddExists) {
      prompt
        ..writeln('作成先にファイルが既にあります。上書きせず、別の新規パスでファイル作成案を出し直してください。')
        ..writeln('既存パスの上書きと Update File は禁止。');
    } else if (addExistsOnly) {
      prompt.writeln(codingAddFileExistsAutoReproposeLead);
    } else {
      prompt
        ..writeln('変更が適用に失敗。ディスク／エディタの現状を正として修正案を出し直せ。')
        ..writeln(currentLine);
    }
    if (anyAddExists && !addExistsOnly) {
      prompt.writeln('既に存在するパスへの Add File は不可。各対象の指示が指定した1種類だけを出す。');
    }
    if (anyEmptyTarget) {
      prompt.writeln('未作成／空ファイルは *** Add File: 相対パス と + 行のみでよい（文脈行や - 行は不要）。');
    }
    final onlyNewPath = anyChooseNewPath && !anyReviseExisting && !anyAddExists;
    final prescribedAddOnly =
        anyPrescribedAdd &&
        !anyPrescribedUpdate &&
        !anyReviseExisting &&
        !anyChooseNewPath;
    if (!onlyNewPath &&
        !prescribedAddOnly &&
        (!anyEmptyTarget || anyAddExists || anyReviseExisting)) {
      if (anyPrescribedAdd && anyPrescribedUpdate) {
        prompt.writeln('Update の対象は -/+。Add の対象は + のみ。対象を混ぜない。');
      } else {
        prompt.writeln('既存ファイルの修正は現状に一致する - 行で消し、+ 行で入れること（+ のみ追記は禁止）。');
      }
    }
    prompt
      ..writeln()
      ..writeAll(blocks, '\n\n');

    await _runAgentTurn(
      emit,
      userText: prompt.toString(),
      clearDraft: false,
      honorEditLastUser: false,
      pendingOverride: pending,
    );
  }

  Future<String> _loadCurrentFileText(String relativePath) async {
    final root = state.workspaceRoot;
    if (root == null) return '';
    final rel = relativePath.replaceAll('\\', '/');
    final open = state.openTabs
        .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
        .firstOrNull;
    if (open != null) return open.content;
    final file = _fileAt(rel);
    if (file != null && await file.exists()) {
      try {
        return await CodingTextFile.read(file);
      } catch (_) {}
    }
    return '';
  }

  /// 空でないファイルがディスクまたは開いているタブにあるか。
  bool _workspaceFileOccupied(String relativePath) {
    final rel = relativePath.replaceAll('\\', '/');
    final open = state.openTabs
        .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
        .firstOrNull;
    if (open != null) return open.content.trim().isNotEmpty;
    final root = state.workspaceRoot;
    if (root == null) return false;
    final file = _fileAt(rel);
    if (file == null) return false;
    if (!file.existsSync()) return false;
    try {
      return file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// ファイルが無いときは null。空ファイルは空文字。
  Future<String?> _loadExistingFileText(String relativePath) async {
    final rel = relativePath.replaceAll('\\', '/');
    if (CodingFlowFile.isFlowPath(rel)) return null;
    final open = state.openTabs
        .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
        .firstOrNull;
    if (open != null) return open.content;
    final root = state.workspaceRoot;
    if (root == null) return null;
    final file = _fileAt(rel);
    if (file == null) return null;
    if (!await file.exists()) return null;
    try {
      return await CodingTextFile.read(file);
    } catch (_) {
      return null;
    }
  }

  /// 検証ログのパスを最大5件、未開封を優先して読む。
  Future<List<({String path, String body})>> _preloadVerifyFixBodies(
    String log,
  ) async {
    final ordered = codingVerifyPreloadPaths(
      logPaths: codingVerifyLogPaths(log),
      opened: _verifyOpenedPaths,
      unopened: _verifyUnopenedPaths,
    );
    final out = <({String path, String body})>[];
    for (final path in ordered) {
      if (out.length >= state.harness.readFilesPerBatch) break;
      final body = await _loadExistingFileText(path);
      if (body == null) {
        _verifyUnopenedPaths.add(path);
        continue;
      }
      _verifyOpenedPaths.add(path);
      out.add((path: path, body: body));
    }
    return out;
  }

  String _buildReproposeBlock({
    required String relativePath,
    required String currentContent,
    required String failedDiff,
    required _CodingReproposeKind kind,
    CodingAddConflictPlan? plan,
    CodingPatchFailure? failure,
    bool showCurrent = true,
  }) {
    final maxChars = state.harness.reproposeMaxChars;
    final body = currentContent.length > maxChars
        ? '${currentContent.substring(0, maxChars)}\n…（省略）'
        : currentContent;
    final emptyHint = body.trim().isEmpty
        ? (relativePath.contains('/')
              ? '（ファイルが空、または未作成。*** Add File: $relativePath で新規作成可）'
              : '（未作成。ファイル名だけなので、ディレクトリ付きの別パスで *** Add File すること）')
        : body;
    final guidance = plan != null
        ? plan.instruction
        : switch (kind) {
            _CodingReproposeKind.addExists =>
              'このパスだけを *** Update File: $relativePath で直す。'
                  'Add File は出さない。別パスは出さない。説明だけで終わらない。',
            _CodingReproposeKind.addReviseExisting =>
              'このパスは既に存在します。新規作成も別パスへの退避もしない。'
                  '【現状】を正として、提案の意図を *** Update File: $relativePath の文脈行＋-／+ で既存ファイルへ反映する。'
                  'Add File は出さない。置換範囲は書かない。'
                  '新規挿入は位置必須（前後文脈、または挿入行）。'
                  '文脈も挿入行も無い + だけの提案は禁止。',
            _CodingReproposeKind.addChooseNewPath =>
              'このパスは既に存在するため上書きしない。Update File にもしない。'
                  '同じ内容を、衝突しない別のディレクトリ付き相対パスの *** Add File で出し直す。'
                  'Patch 直前に 配置先: を書き、Add File 行と一致させる。',
            _CodingReproposeKind.addOrEmpty => _reproposeAddPathGuidance(
              relativePath,
            ),
            _CodingReproposeKind.generic =>
              body.trim().isEmpty
                  ? _reproposeAddPathGuidance(relativePath)
                  : '既存ファイルなので -（削除）と +（追加）のペア必須。'
                        '新規挿入だけは前後文脈＋+、または挿入行: N＋+ で位置を必ず示す。'
                        '文脈も挿入行も無い + だけの提案は禁止（カーソル挿入は無い）。'
                        '前後の文脈行（先頭スペース）を付け、現状の行と完全一致する - 行で当てる。'
                        '置換範囲は書かない（行番号は使わない）。',
          };
    final avoid = plan != null && plan.avoidPath.isNotEmpty
        ? '触らないパス: ${plan.avoidPath}\n'
        : '';
    final currentBlock = showCurrent
        ? '''
【現状（これを正とする）】
```
$emptyHint
```
'''
        : '【現状】同じファイルの上の【現状】と同じ。\n';
    final reasonBlock = failure == null
        ? ''
        : '''
【適用できなかった理由】
${failure.detail}

''';
    return '''
対象ファイル: $relativePath

$currentBlock
$reasonBlock【適用できなかった提案】
```
$failedDiff
```

上記現状に合わせて同じ変更意図の Begin/End Patch だけを出し直すこと。
$avoid$guidance
''';
  }

  Future<void> _refreshSymbolMap() async {
    final index = symbolIndex;
    final root = state.workspaceRoot;
    if (index == null || !index.isReady || root == null || root.isEmpty) {
      _symbolMap = '';
      return;
    }
    final files = <({String relativePath, String content})>[];
    final seen = <String>{};
    void add(String rel, String content) {
      final key = rel.replaceAll('\\', '/');
      if (!seen.add(key)) return;
      final lower = key.toLowerCase();
      if (!lower.endsWith('.dart') && !lower.endsWith('.swift')) return;
      files.add((relativePath: key, content: content));
    }

    for (final file in state.attachedOpenFiles) {
      add(file.relativePath, file.content);
    }
    final active = state.activeTabPath;
    if (active != null) {
      for (final tab in state.openTabs) {
        if (tab.relativePath == active) {
          add(tab.relativePath, tab.content);
          break;
        }
      }
    }
    for (final tab in state.openTabs) {
      add(tab.relativePath, tab.content);
    }
    try {
      _symbolMap = await index
          .signatureMap(files)
          .timeout(const Duration(seconds: 8), onTimeout: () => '');
    } catch (_) {
      _symbolMap = '';
    }
  }

  Future<void> _runAgentTurn(
    Emitter<CodingAssistState> emit, {
    required String userText,
    required bool clearDraft,
    required bool honorEditLastUser,
    List<CodingProposedPatch>? pendingOverride,
    List<CodingPromptAction> fixedPrompts = const [],
    String requestText = '',
    bool recordComposerAttachments = false,
    List<CodingHistoryChip>? historyChips,
    List<({String path, String body})> preloadReads = const [],
    bool failContext = false,
  }) async {
    final isLog = state.isLogInvestigateMode;
    final root = state.workspaceRoot;
    final thread = state.thread;
    if (userText.trim().isEmpty || thread == null) return;
    if (!isLog && root == null) return;
    if (!state.isAgentLlmUsable) {
      emit(state.copyWith(errorMessage: 'コーディング用 LLM が利用できません'));
      return;
    }
    if (state.isGenerating) return;
    final effectiveRoot = root ?? _logInvestigateWorkspaceKey;

    await _refreshSymbolMap();

    if (_autoSleepDeadlineReached) return;
    _cancelRequested = false;
    _autoSuppliedNamedPaths = false;

    final trackAutoSleep = _autoCycleDepth == 0;
    _autoCycleDepth++;
    final previousPreload = _turnPreloadReads;
    _turnPreloadReads = preloadReads;
    final previousFailContext = _agentTurnFailContext;
    _agentTurnFailContext = failContext;
    final previousForceFetchUrl = _agentTurnForceFetchUrl;
    _agentTurnForceFetchUrl =
        fixedPrompts.contains(CodingPromptAction.fetchUrlInvestigate) ||
        state.appliedPromptActions.contains(
          CodingPromptAction.fetchUrlInvestigate,
        ) ||
        codingExtractHttpUrls(userText).isNotEmpty ||
        codingExtractHttpUrls(requestText).isNotEmpty;
    var autoSleepLatched = false;
    try {
      var baseMessages = thread.messages;
      var pending = List<CodingProposedPatch>.from(
        pendingOverride ?? state.pendingPatches,
      );
      var workingThread = thread;
      if (honorEditLastUser && state.isEditingLastUser) {
        final cut = state.lastUserMessageIndex;
        if (cut != null) {
          baseMessages = baseMessages.sublist(0, cut);
          pending = const [];
          if (cut < thread.compactedUpToExclusive) {
            workingThread = thread.copyWith(clearCompacted: true);
          }
        }
      }

      final cycleRequest = requestText.trim();
      final chips =
          historyChips ??
          (recordComposerAttachments
              ? _historyChipsFromState()
              : const <CodingHistoryChip>[]);
      final imagePaths = recordComposerAttachments
          ? List<String>.from(state.pendingImagePaths)
          : const <String>[];
      final userMsg = CodingChatMessage(
        role: CodingMessageRole.user,
        content: userText,
        at: DateTime.now(),
        fixedPrompts: fixedPrompts,
        requestText: cycleRequest.isEmpty ? null : cycleRequest,
        historyChips: chips,
        imagePaths: imagePaths,
      );
      var messages = [...baseMessages, userMsg];
      var title = thread.title;
      if (CodingThread.isPlaceholderTitle(title)) {
        final fileCount = chips
            .where((chip) => chip.kind == CodingHistoryChipKind.file)
            .length;
        final source = cycleRequest.isNotEmpty
            ? cycleRequest
            : (fileCount > 0 ? 'ファイル $fileCount 件' : userText);
        title = source.length > 40 ? '${source.substring(0, 40)}…' : source;
      }
      var current = workingThread.copyWith(
        title: title,
        messages: messages,
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      final summaryBefore = workingThread.compactedSummary;

      // §5.7: 送信前に見積。自動実行 OFF は 85% でテンプレ圧縮。
      // 自動実行 ON は各 API 送信で作業記憶へ組み直す（§5.7.6）。85% は待たない。
      final autoExecute = state.localLlm.codingAutoApplyPatches;
      var used = _estimateUsedTokens(
        messages: messages,
        draft: '',
        thread: current,
        clearAttached: clearDraft,
        clearAttachedOpenFiles: clearDraft,
        clearAttachedFolderStructures: clearDraft,
      );
      if (!autoExecute &&
          CodingContextEstimator.shouldAutoCompact(
            usedTokens: used,
            contextSize: state.contextSize,
            autoCompactRatio: state.harness.autoCompactRatio,
          )) {
        final compacted = _compactThread(current);
        if (compacted != null) {
          current = compacted;
          used = _estimateUsedTokens(
            messages: messages,
            draft: '',
            thread: current,
            clearAttached: clearDraft,
            clearAttachedOpenFiles: clearDraft,
            clearAttachedFolderStructures: clearDraft,
          );
        }
      }
      var warn = _warningFor(used);
      if (current.compactedSummary != null &&
          warn != CodingContextWarningLevel.block) {
        warn = CodingContextWarningLevel.compacted;
      }
      current = current.copyWith(contextWarningLevel: warn);

      if (warn == CodingContextWarningLevel.block) {
        emit(
          state.copyWith(
            thread: current,
            usedTokens: used,
            warningLevel: warn,
            errorMessage: 'コンテキスト上限のため送信できません。「圧縮」を試すか、新規会話を始めてください。',
          ),
        );
        return;
      }

      if (trackAutoSleep) {
        autoSleepLatched = _beginAutoSleepCycle(emit);
      }

      emit(
        state.copyWith(
          thread: current,
          draft: clearDraft ? '' : state.draft,
          bumpDraftEpoch: clearDraft,
          clearAppliedPromptActions: clearDraft,
          isGenerating: true,
          agentProgress: _progress(
            _flutterVerifyReportTurn
                ? CodingAgentPhase.report
                : CodingAgentPhase.generate,
          ),
          isEditingLastUser: false,
          streamingText: '',
          clearGenerationTrace: true,
          pendingPatches: pending,
          clearError: true,
          clearAttachedSelection: clearDraft,
          clearAttachedOpenFiles: clearDraft,
          clearAttachedFolderStructures: clearDraft,
          clearPendingImages: clearDraft,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage:
              current.compactedSummary != null &&
                  summaryBefore != current.compactedSummary
              ? 'コンテキストを圧縮して生成中…'
              : (autoExecute && messages.length > 1)
              ? 'コンテキストを圧縮して生成中…'
              : '生成中…',
        ),
      );

      final index = state.index;
      final openBuffers = <String, String>{
        for (final tab in state.openTabs) tab.relativePath: tab.content,
      };
      final caps = _retrieveCapabilities(
        forceDocs: state.appliedPromptActions.contains(
          CodingPromptAction.fetchLatestDocs,
        ),
        forceFetchUrl:
            _agentTurnForceFetchUrl ||
            state.appliedPromptActions.contains(
              CodingPromptAction.fetchUrlInvestigate,
            ) ||
            codingExtractHttpUrls(state.draft).isNotEmpty,
        failContext: _agentTurnFailContext,
      );
      final docsFetcher = !isLog && caps.docs
          ? CodingLibraryDocsFetcher(workspaceRoot: effectiveRoot)
          : null;
      final urlFetcher = !isLog && caps.fetchUrl ? CodingUrlFetcher() : null;
      final communityFetcher = !isLog && caps.community
          ? CodingCommunitySearchFetcher()
          : null;
      final registryChecker = !isLog && caps.docs
          ? CodingRegistryApiChecker(workspaceRoot: effectiveRoot)
          : null;
      final localRagStore = CodingLocalRagStore();
      final logPackId = state.selectedLogPackId ?? '';
      final tools = CodingAgentTools(
        effectiveRoot,
        folders: isLog
            ? const []
            : (state.workspaceFolders.length > 1
                  ? state.workspaceFolders
                  : const []),
        indexedFiles: isLog ? const [] : _qualifiedRelativeFiles(),
        indexedDirectories: isLog ? const [] : _qualifiedRelativeDirectories(),
        rootLabel: index?.rootLabel,
        openBuffers: isLog ? const {} : openBuffers,
        symbols: isLog ? null : symbolIndex,
        webLibraryDocsEnabled: !isLog && caps.docs,
        logInvestigateOnly: isLog,
        logRetrieveFetch: !isLog
            ? null
            : ({
                required String query,
                String? level,
                String? logStream,
                String? from,
                String? to,
                int? limit,
              }) {
                return logInvestigateRetrieve(
                  store: _logStore,
                  packId: logPackId,
                  query: query,
                  level: level,
                  logStream: logStream,
                  from: from,
                  to: to,
                  limit: limit ?? logInvestigateRetrieveMaxHits,
                );
              },
        logOpenChunkFetch: !isLog
            ? null
            : ({required String id, int? context}) {
                return logInvestigateOpenChunk(
                  store: _logStore,
                  packId: logPackId,
                  id: id,
                  context: context ?? 2,
                );
              },
        libraryDocsFetch: docsFetcher == null
            ? null
            : ({
                required String library,
                required String query,
                String? version,
                String ecosystem = 'auto',
              }) {
                return docsFetcher.fetch(
                  library: library,
                  query: query,
                  version: version,
                  ecosystem: ecosystem,
                );
              },
        urlFetch: urlFetcher == null
            ? null
            : ({required String url, int? maxChars}) {
                return urlFetcher.fetch(url: url, maxChars: maxChars);
              },
        capabilities: isLog ? null : caps,
        communitySearchFetch: communityFetcher == null
            ? null
            : ({required String query, String channel = 'auto'}) {
                return communityFetcher.search(query: query, channel: channel);
              },
        localRetrieveFetch: isLog || !caps.localWorkspace
            ? null
            : ({required String query}) async {
                final indexer = CodingLocalRagIndexer(
                  workspaceRoot: effectiveRoot,
                );
                final chunks = await indexer.build(
                  index?.relativeFiles ?? const [],
                );
                return codingLocalRetrieve(query: query, chunks: chunks);
              },
        saveUpstreamMemo: isLog || !caps.localMemos
            ? null
            : ({required String title, required String body}) async {
                final memos = await localRagStore.saveMemo(
                  workspaceRoot: effectiveRoot,
                  title: title,
                  body: body,
                );
                return '保存しました（${memos.length} 件中の1件）\n'
                    'title: $title\n---\n$body';
              },
        retrieveUpstreamMemo: isLog || !caps.localMemos
            ? null
            : ({required String query}) async {
                final memos = await localRagStore.loadMemos(effectiveRoot);
                return codingRetrieveUpstreamMemos(query: query, memos: memos);
              },
        registryApiCheck: registryChecker == null
            ? null
            : ({
                required String library,
                required String symbol,
                String? version,
                String ecosystem = 'auto',
              }) async {
                final result = await registryChecker.check(
                  library: library,
                  symbol: symbol,
                  version: version,
                  ecosystem: ecosystem,
                );
                return codingFormatRegistryApiResult(result);
              },
        readCharLimit: state.harness.maxReadChars,
        grepHitLimit: state.harness.maxGrepHits,
        listEntryLimit: state.harness.maxListEntries,
        pathCandidateLimit: state.harness.maxPathCandidates,
        readFailureLimit: state.harness.maxReadFailuresPerPath,
      );
      tools.noteSuppliedPaths(
        _composerFileBodies(userMsg.content).map((file) => file.path),
      );
      for (final read in _turnPreloadReads) {
        tools.noteSuccessfulRead(read.path);
      }
      // このターンで実行したツールの記録。同じ呼び出しは二度実行しない。
      final ledger = CodingToolLedger();
      final system = _systemPromptFor(root);
      final codingSettings = state.agentChatSettings(
        strataModelId: _strataServerLauncher.resolvedModelId,
      );
      var lastStreamEmit = DateTime.fromMillisecondsSinceEpoch(0);
      // tool 実行後は必ず後続の LLM 応答が必要（無いのに完了にしない）
      var needsFollowUpAfterTools = false;
      // 新しく分かることが無い応答（実行済みの呼び出しと既読だけ）が続いた回数。
      var noProgressStreak = 0;
      var unclosedPatchRetried = false;
      var registryGuardRetried = false;
      var toolFormatRetried = false;
      // 調査を打ち切って終えたときの、フッターの最終表示。
      String? endStatus;
      // 思考 ON 時は長考しやすいので、短い思考指示を system に足す
      final guide = state.harness.thinkingGuideChars;
      final baseSystem = codingSettings.thinkingEnabled
          ? '$system\n\n'
                '【思考モード時】思考は短く（目安$guide字以内）。'
                'プロンプト規則を最初から順に照合したり、方針を長く検討したりしない。'
                '各指示の「出す前の確認」だけを1回行い、すぐ ```tool か完了の形を出す。'
                '終わらない長考は失敗とみなす。'
          : system;
      final omitReadFile = state.localLlm.codingAutoOmitsReadFile;
      final streamSystem = isLog
          ? baseSystem
          : omitReadFile
          ? '$baseSystem\n\n$codingAutoExecuteNoReadFileSuffix'
          : autoExecute
          ? '$baseSystem\n\n$codingAutoExecuteAllowReadFileSuffix'
          : baseSystem;

      try {
        final maxSteps = autoExecute
            ? max(state.harness.maxAgentSteps, state.harness.maxAgentStepsAuto)
            : state.harness.maxAgentSteps;
        for (var step = 0; step < maxSteps; step++) {
          if (_cancelRequested) break;

          if (needsFollowUpAfterTools && !emit.isDone) {
            emit(state.copyWith(agentStatusMessage: 'ツール結果を踏まえて再生成中…'));
          }

          used = _estimateUsedTokens(
            messages: messages,
            draft: '',
            thread: current,
          );
          if (!autoExecute &&
              CodingContextEstimator.shouldAutoCompact(
                usedTokens: used,
                contextSize: state.contextSize,
                autoCompactRatio: state.harness.autoCompactRatio,
              )) {
            final compacted = _compactThread(
              current.copyWith(messages: messages),
            );
            if (compacted != null) {
              current = compacted;
              messages = current.messages;
              used = _estimateUsedTokens(
                messages: messages,
                draft: '',
                thread: current,
              );
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    thread: current,
                    usedTokens: used,
                    warningLevel: CodingContextWarningLevel.compacted,
                    agentStatusMessage: 'コンテキストを圧縮しました',
                  ),
                );
              }
            }
          }
          warn = _warningFor(used);
          if (warn == CodingContextWarningLevel.block) {
            if (!emit.isDone) {
              emit(
                state.copyWith(
                  thread: current.copyWith(
                    messages: messages,
                    contextWarningLevel: warn,
                  ),
                  usedTokens: used,
                  warningLevel: warn,
                  isGenerating: false,
                  streamingText: '',
                  agentStatusMessage: 'コンテキスト上限のため停止しました',
                  errorMessage: 'コンテキスト上限のため続行できません。新規会話を始めてください。',
                ),
              );
            }
            return;
          }

          final apiMessages = _apiMessagesWithImages(
            _withPreloadReads(
              CodingApiContextBuilder.buildApiMessages(
                _messagesWithFreshWrites(messages),
                compactedSummary: current.compactedSummary,
                compactedUpToExclusive: current.compactedUpToExclusive,
                symbolTools: symbolIndex?.isReady == true,
                autoExecute: autoExecute,
                pendingPatchPaths: _pendingPatchPaths(current),
                harness: state.harness,
              ),
            ),
            messages,
          );

          _resetStreamGuard();
          var reply = await _localLlmClient.chatMessagesStream(
            settings: codingSettings,
            messages: apiMessages,
            temperature: state.harness.temperature,
            maxTokens: state.harness.maxTokens > 0
                ? state.harness.maxTokens
                : null,
            requestTimeout: Duration(
              minutes: state.harness.requestTimeoutMinutes,
            ),
            maxReasoningChars: state.harness.reasoningAbortChars,
            systemPrompt: streamSystem,
            isCancelled: _generationCancelled,
            onProgress: (progress) {
              _noteGenerationRepeat(progress);
              if (_repeatAbort) return;
              if (progress.partialText.isNotEmpty &&
                  progress.phase == AiGenerationPhase.generating) {
                final now = DateTime.now();
                if (now.difference(lastStreamEmit) <
                    const Duration(milliseconds: 50)) {
                  return;
                }
                lastStreamEmit = now;
                if (!emit.isDone) {
                  emit(state.copyWith(streamingText: progress.partialText));
                }
              }
            },
          );

          if (_cancelRequested) {
            _resetStreamGuard();
            final partial = reply.trim();
            if (partial.isNotEmpty || needsFollowUpAfterTools) {
              final note = partial.isEmpty ? '（再生成が停止されました・応答なし）' : partial;
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      note,
                    ),
                    streamingText: '',
                  ),
                );
              }
            }
            break;
          }
          final settled = _settleRunawayReply(reply);
          if (settled != null) {
            reply = settled.reply;
            if (!emit.isDone) {
              emit(
                state.copyWith(
                  streamingText: '',
                  generationTrace: _appendGenerationTrace(
                    state.generationTrace,
                    settled.note,
                  ),
                  agentStatusMessage: settled.status,
                ),
              );
            }
          }

          if (reply.trim().isEmpty) {
            throw StateError(
              needsFollowUpAfterTools
                  ? 'ツール実行後の再生成が空応答でした'
                  : 'llama-server から空の応答が返りました',
            );
          }

          // 後続応答を受け取った
          needsFollowUpAfterTools = false;

          final parsed = CodingFenceParser.parse(reply);
          final assistantMsg = CodingChatMessage(
            role: CodingMessageRole.assistant,
            content: _assistantBubbleText(parsed),
            at: DateTime.now(),
            // 次ステップの API には tool フェンス付きの生応答を渡す
            llmContent: reply,
          );
          messages = [...messages, assistantMsg];
          final pendingBeforePatches = pending;
          if (parsed.patches.isNotEmpty) {
            // 調査ツールの前後で同じ Add File を繰り返してもカードは1枚。
            pending = CodingFenceParser.mergePatches(
              pending,
              _patchesOmittingCards(parsed.patches),
            );
            pending = await _markExistingAddFiles(pending);
          }

          // A3: 外部パッケージに無い API を使う Patch はカードにせず1回書き直させる。
          if (!registryGuardRetried &&
              parsed.patches.isNotEmpty &&
              parsed.toolCalls.isEmpty &&
              caps.docs) {
            final misses = await _registryApiGuardMisses(
              effectiveRoot,
              parsed.patches,
            );
            if (misses.isNotEmpty) {
              registryGuardRetried = true;
              pending = pendingBeforePatches;
              final repair = codingRegistryApiGuardRepairMessage(
                misses: misses,
                requestText: userMsg.requestText ?? '',
                promptLabels: [
                  for (final a in userMsg.fixedPrompts) a.shortLabel,
                ],
              );
              messages = [
                ...messages,
                CodingChatMessage(
                  role: CodingMessageRole.user,
                  content: repair,
                  at: DateTime.now(),
                ),
              ];
              current = current.copyWith(
                messages: messages,
                pendingPatches: pending
                    .where((p) => p.status != CodingPatchStatus.rejected)
                    .toList(),
                updatedAt: DateTime.now(),
              );
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    thread: current,
                    pendingPatches: current.pendingPatches,
                    streamingText: '',
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      '（レジストリ／API ガード: 存在しない API のため書き直させます）\n$repair',
                    ),
                    agentStatusMessage: '存在しない API のため書き直しています',
                  ),
                );
              }
              needsFollowUpAfterTools = true;
              continue;
            }
          }

          // 適用済みカードは残す（却下済みのみ除外）
          final visiblePatches = pending
              .where((p) => p.status != CodingPatchStatus.rejected)
              .toList();
          current = current.copyWith(
            messages: messages,
            pendingPatches: visiblePatches,
            updatedAt: DateTime.now(),
          );
          final stepTrace = _appendGenerationTrace(
            state.generationTrace,
            reply,
          );
          emit(
            state.copyWith(
              thread: current,
              pendingPatches: visiblePatches,
              streamingText: '',
              generationTrace: stepTrace,
              agentStatusMessage: parsed.toolCalls.isEmpty
                  ? '応答完了'
                  : 'ツール実行中（${parsed.toolCalls.length}）…',
            ),
          );

          if (await _observeAutoLoopAnswer(
            emit,
            rawReply: reply,
            parsed: parsed,
          )) {
            return;
          }

          if (parsed.toolCalls.isEmpty) {
            // 閉じ忘れ／Update・Add 見出し落ちでカード 0 件なら、1回だけ書き直させる。
            if (!unclosedPatchRetried &&
                parsed.patches.isEmpty &&
                codingReplyHasBrokenPatchFormat(reply) &&
                codingMayRetryUnclosedPatch(userMsg.fixedPrompts) &&
                codingAutoExecuteNamedPaths(
                  toolCalls: const [],
                  replyText: reply,
                ).isEmpty) {
              unclosedPatchRetried = true;
              final unclosed = codingReplyHasUnclosedPatch(reply);
              final retryText = codingBrokenPatchRepairMessage(
                reply: reply,
                requestText: userMsg.requestText ?? '',
                fixedPrompts: userMsg.fixedPrompts,
              );
              messages = [
                ...messages,
                CodingChatMessage(
                  role: CodingMessageRole.user,
                  content: retryText,
                  at: DateTime.now(),
                ),
              ];
              current = current.copyWith(
                messages: messages,
                updatedAt: DateTime.now(),
              );
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    thread: current,
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      unclosed
                          ? '（End Patch が無いため、カードにせず書き直させます）\n$retryText'
                          : '（Update／Add File 見出しが無いため、カードにせず書き直させます）\n$retryText',
                    ),
                    streamingText: '',
                    agentStatusMessage: unclosed
                        ? 'End Patch が無いため書き直しています'
                        : 'ファイル見出しが無いため書き直しています',
                  ),
                );
              }
              needsFollowUpAfterTools = true;
              continue;
            }
            // tool フェンスはあるのに1件も呼び出しとして読めない。
            // 黙って完了にせず、1回だけ書式を直させる。
            if (!toolFormatRetried &&
                parsed.patches.isEmpty &&
                codingMalformedToolFenceCount(reply) > 0 &&
                codingAutoExecuteNamedPaths(
                  toolCalls: const [],
                  replyText: reply,
                ).isEmpty) {
              toolFormatRetried = true;
              final repairText = codingToolFormatRepairMessage();
              messages = [
                ...messages,
                CodingChatMessage(
                  role: CodingMessageRole.tool,
                  content: repairText,
                  at: DateTime.now(),
                  toolName: 'tool_format',
                ),
              ];
              current = current.copyWith(
                messages: messages,
                updatedAt: DateTime.now(),
              );
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    thread: current,
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      '（tool フェンスを読めなかったため、書き直させます）\n$repairText',
                    ),
                    streamingText: '',
                    agentStatusMessage: 'ツールの書式を直させています',
                  ),
                );
              }
              needsFollowUpAfterTools = true;
              continue;
            }
            if (omitReadFile &&
                parsed.patches.isEmpty &&
                codingAutoExecuteNamedPaths(
                  toolCalls: const [],
                  replyText: reply,
                ).isNotEmpty) {
              final supplied = await _supplyNamedPathsInsteadOfReadFile(
                emit,
                tools: tools,
                messages: messages,
                thread: current,
                pending: pending,
                systemPrompt: streamSystem,
                settings: codingSettings,
                symbolToolsReady: symbolIndex?.isReady == true,
                requestText: userMsg.requestText ?? '',
                fixedPrompts: userMsg.fixedPrompts,
                composerContent: userMsg.content,
                replyText: reply,
                readCalls: const <CodingToolCall>[],
              );
              if (supplied == null) return;
              messages = supplied.messages;
              current = supplied.thread;
              pending = supplied.pending;
            }
            break;
          }

          if (omitReadFile &&
              parsed.toolCalls.any((call) => call.name == 'read_file')) {
            if (parsed.patches.isNotEmpty) {
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      '（自動実行では read_file を開かず、変更案を採用します）',
                    ),
                  ),
                );
              }
              needsFollowUpAfterTools = false;
              break;
            }
            final supplied = await _supplyNamedPathsInsteadOfReadFile(
              emit,
              tools: tools,
              messages: messages,
              thread: current,
              pending: pending,
              systemPrompt: streamSystem,
              settings: codingSettings,
              symbolToolsReady: symbolIndex?.isReady == true,
              requestText: userMsg.requestText ?? '',
              fixedPrompts: userMsg.fixedPrompts,
              composerContent: userMsg.content,
              replyText: reply,
              readCalls: parsed.toolCalls,
            );
            if (supplied == null) return;
            messages = supplied.messages;
            current = supplied.thread;
            pending = supplied.pending;
            needsFollowUpAfterTools = false;
            break;
          }

          // 同じ応答の重複、実行済みの呼び出し、上限超過は実行しない。
          final plan = codingPlanToolBatch(
            parsed.toolCalls,
            ledger: ledger,
            alreadyRead: tools.hasReadPath,
            limit: _toolCallLimit,
          );
          // 既読・実行済みだけの応答に加え、grep／list_dir だけの連続も進まないとみなす。
          final searchOnly =
              codingIsSearchOnlyBatch(plan.execute) && parsed.patches.isEmpty;
          noProgressStreak = codingAdvanceRepeatReadStreak(
            noProgressStreak,
            repeatOnly: plan.noProgress || searchOnly,
          );
          if (codingRepeatReadStreakReached(noProgressStreak)) {
            if (parsed.patches.isNotEmpty) {
              // 変更案は出ている。調査の続きは捨てて、その案で進める。
              if (!emit.isDone) {
                emit(
                  state.copyWith(
                    generationTrace: _appendGenerationTrace(
                      state.generationTrace,
                      '（同じ調査が続いたため実行せず、変更案を採用します）',
                    ),
                  ),
                );
              }
              needsFollowUpAfterTools = false;
              break;
            }
            if (!autoExecute) {
              final stopped = await _stopForNoProgress(
                emit,
                ledger: ledger,
                plan: plan,
                messages: messages,
                thread: current,
                searchOnly: searchOnly,
              );
              messages = stopped.messages;
              current = stopped.thread;
              endStatus = '同じ調査が続いたため止めました';
              needsFollowUpAfterTools = false;
              break;
            }
            needsFollowUpAfterTools = true;
            if (!emit.isDone) {
              emit(
                state.copyWith(
                  generationTrace: _appendGenerationTrace(
                    state.generationTrace,
                    searchOnly
                        ? '（grep／list_dir だけの応答が'
                              '$codingRepeatReadStreakLimit回続いたため、'
                              '残りステップを使わず検査に入ります）'
                        : '（実行済みの呼び出しと既読の read_file だけの応答が'
                              '$codingRepeatReadStreakLimit回続いたため、'
                              '残りステップを使わず検査に入ります）',
                  ),
                  agentStatusMessage: '同じ調査が続いたため検査します',
                ),
              );
            }
            final retrieved = await _openTopHitFiles(
              emit,
              tools: tools,
              ledger: ledger,
              messages: messages,
              thread: current,
              composerContent: userMsg.content,
            );
            messages = retrieved.messages;
            current = retrieved.thread;
            final continued = await _completeReadLimitCheck(
              emit,
              tools: tools,
              messages: messages,
              thread: current,
              pending: pending,
              systemPrompt: streamSystem,
              settings: codingSettings,
              symbolToolsReady: symbolIndex?.isReady == true,
              requestText: userMsg.requestText ?? '',
              fixedPrompts: userMsg.fixedPrompts,
              attachedReads: [
                ..._composerFileBodies(userMsg.content),
                ...retrieved.reads,
              ],
            );
            if (continued == null) return;
            messages = continued.messages;
            current = continued.thread;
            pending = continued.pending;
            if (continued.resumeLoop) {
              noProgressStreak = 0;
              needsFollowUpAfterTools = true;
              continue;
            }
            needsFollowUpAfterTools = false;
            break;
          }

          messages = await _executeToolBatch(
            emit,
            tools,
            plan.execute,
            messages,
            fixedPrompts: userMsg.fixedPrompts,
            ledger: ledger,
            skipped: plan.skipped,
            noProgress: plan.noProgress,
            autoExecute: autoExecute,
            omitReadFile: omitReadFile,
          );
          current = current.copyWith(
            messages: messages,
            updatedAt: DateTime.now(),
          );
          needsFollowUpAfterTools = !_cancelRequested;
          emit(
            state.copyWith(
              thread: current,
              agentStatusMessage: needsFollowUpAfterTools
                  ? 'ツール結果を踏まえて再生成中…'
                  : state.agentStatusMessage,
            ),
          );
        }

        if (needsFollowUpAfterTools && !_cancelRequested && autoExecute) {
          // 検索だけでステップを使い切ったときは、ヒットしたファイルを開いてから検査する。
          final retrieved = await _openTopHitFiles(
            emit,
            tools: tools,
            ledger: ledger,
            messages: messages,
            thread: current,
            composerContent: userMsg.content,
          );
          messages = retrieved.messages;
          current = retrieved.thread;
          final continued = await _completeReadLimitCheck(
            emit,
            tools: tools,
            messages: messages,
            thread: current,
            pending: pending,
            systemPrompt: streamSystem,
            settings: codingSettings,
            symbolToolsReady: symbolIndex?.isReady == true,
            requestText: userMsg.requestText ?? '',
            fixedPrompts: userMsg.fixedPrompts,
            attachedReads: [
              ..._composerFileBodies(userMsg.content),
              ...retrieved.reads,
            ],
          );
          if (continued == null) return;
          messages = continued.messages;
          current = continued.thread;
          pending = continued.pending;
          if (continued.resumeLoop) {
            final followUp = await _requestAgentReply(
              emit,
              messages: messages,
              thread: current,
              systemPrompt: streamSystem,
              settings: codingSettings,
              symbolToolsReady: symbolIndex?.isReady == true,
              emptyMessage: '未着手の読み取りのあとの応答が空でした',
            );
            if (followUp == null) return;
            final absorbed = await _absorbAgentReply(
              emit,
              reply: followUp,
              messages: messages,
              thread: current,
              pending: pending,
            );
            if (absorbed == null) return;
            messages = absorbed.messages;
            current = absorbed.thread;
            pending = absorbed.pending;
            if (absorbed.toolCalls.isNotEmpty && !emit.isDone) {
              emit(
                state.copyWith(
                  generationTrace: _appendGenerationTrace(
                    state.generationTrace,
                    '（上限のあと読み取りが続いたため、ここで止めました）',
                  ),
                  agentStatusMessage: '読み取りが続いたため止めました',
                ),
              );
            }
          }
          needsFollowUpAfterTools = false;
        } else if (needsFollowUpAfterTools &&
            !_cancelRequested &&
            !ledger.isEmpty) {
          // 検索を続けたままステップを使い切った。同じ送信をやり直しても同じ
          // 結果になりやすいので、調べた内容と次の手を会話に残して終える。
          final stopped = await _stopForNoProgress(
            emit,
            ledger: ledger,
            messages: messages,
            thread: current,
            stepLimit: true,
          );
          messages = stopped.messages;
          current = stopped.thread;
          endStatus = 'ステップ上限のため調査を止めました';
          needsFollowUpAfterTools = false;
        } else if (needsFollowUpAfterTools && !_cancelRequested) {
          final trace = _appendGenerationTrace(
            state.generationTrace,
            '（ツール実行後の再生成に到達せず終了しました）',
          );
          emit(
            state.copyWith(
              isGenerating: false,
              streamingText: '',
              generationTrace: trace,
              thread: current,
              agentStatusMessage: '生成中断',
              errorMessage: 'ツール実行後の再生成が行われませんでした。もう一度送信してください。',
            ),
          );
          return;
        }

        if (!_cancelRequested) {
          await _maybeAutoApplyPendingPatches(emit);
          current = state.thread ?? current;
        }

        final finalUsed = _estimateUsedTokens(
          messages: current.messages,
          draft: '',
          thread: current,
        );
        var finalWarn = _warningFor(finalUsed);
        if (current.compactedSummary != null &&
            finalWarn != CodingContextWarningLevel.block) {
          finalWarn = CodingContextWarningLevel.compacted;
        }
        current = current.copyWith(contextWarningLevel: finalWarn);
        await _repository.saveThread(current);
        final summaries = await _repository.listSummaries();
        emit(
          state.copyWith(
            isGenerating: false,
            streamingText: '',
            // generationTrace は次ターン開始まで残し、直前ログとして確認可能にする
            thread: current,
            threadSummaries: summaries,
            usedTokens: finalUsed,
            warningLevel: finalWarn,
            agentStatusMessage: _cancelRequested
                ? '停止しました'
                : (endStatus ?? '完了'),
          ),
        );

        // 自動適用失敗分を、現状正で再提案。再提案ターンの末尾で検証する。
        if (!_cancelRequested && _queuedRepropose.isNotEmpty) {
          final queued = List<CodingProposedPatch>.from(_queuedRepropose);
          _queuedRepropose.clear();
          await _startReproposeFromCurrent(emit, queued);
        } else if (!_cancelRequested) {
          await _maybeContinueFlutterVerify(emit);
        }
      } catch (e) {
        // ログは残して原因確認できるようにする（status も完了のままにしない）
        emit(
          state.copyWith(
            isGenerating: false,
            streamingText: '',
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '（エラー: $e）',
            ),
            agentStatusMessage: '生成失敗',
            errorMessage: '生成失敗: $e',
          ),
        );
      }
    } finally {
      _turnPreloadReads = previousPreload;
      _agentTurnFailContext = previousFailContext;
      _agentTurnForceFetchUrl = previousForceFetchUrl;
      _resetStreamGuard();
      _autoCycleDepth--;
      if (trackAutoSleep && autoSleepLatched) {
        await _finishAutoSleepCycle(emit);
      }
    }
  }

  /// 検索でヒットの多かったファイルのうち、索引にあるもの。
  List<String> _topHitFiles(
    CodingToolLedger ledger, {
    bool Function(String path)? exclude,
  }) {
    final indexed = <String>{
      for (final file in state.index?.relativeFiles ?? const <String>[])
        file.replaceAll('\\', '/'),
    };
    return ledger.topHitFiles(
      accept: (path) {
        if (indexed.isNotEmpty && !indexed.contains(path)) return false;
        return exclude == null || !exclude(path);
      },
    );
  }

  /// 自動実行 OFF で調査が進まないとき、調べた内容と次の手を会話に残して止める。
  ///
  /// 同じ呼び出しを最後まで繰り返させない。止めたあとは人が対象を絞れるよう、
  /// 検索でヒットの多かったファイルをリンクで示す。
  Future<({List<CodingChatMessage> messages, CodingThread thread})>
  _stopForNoProgress(
    Emitter<CodingAssistState> emit, {
    required CodingToolLedger ledger,
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    CodingToolBatchPlan? plan,
    bool stepLimit = false,
    bool searchOnly = false,
  }) async {
    final now = DateTime.now();
    final text = codingNoProgressStopText(
      ledger: ledger,
      candidates: _topHitFiles(ledger),
      stepLimit: stepLimit,
      searchOnly: searchOnly,
    );
    messages = [
      ...messages,
      if (plan != null)
        CodingChatMessage(
          role: CodingMessageRole.tool,
          content: ledger.report(
            skipped: plan.skipped,
            noProgress: true,
            limit: _toolCallLimit,
          ),
          at: now,
          toolName: 'tool_ledger',
        ),
      CodingChatMessage(
        role: CodingMessageRole.assistant,
        content: text,
        at: now,
      ),
    ];
    thread = thread.copyWith(messages: messages, updatedAt: now);
    if (!emit.isDone) {
      emit(
        state.copyWith(
          thread: thread,
          streamingText: '',
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            stepLimit
                ? '（ツール呼び出しがステップ上限まで続いたため、ここで止めました）'
                : searchOnly
                ? '（grep／list_dir だけの応答が'
                      '$codingRepeatReadStreakLimit回続いたため、ここで止めました）'
                : '（実行済みの呼び出しと既読の read_file だけの応答が'
                      '$codingRepeatReadStreakLimit回続いたため、ここで止めました）',
          ),
          agentStatusMessage: stepLimit
              ? 'ステップ上限のため調査を止めました'
              : '同じ調査が続いたため止めました',
        ),
      );
    }
    return (messages: messages, thread: thread);
  }

  /// 自動実行で調査が進まないとき、検索でヒットの多かったファイルをアプリが開く。
  ///
  /// モデルが検索だけを続け、本文を1件も持っていないときに限る（添付・先渡し・
  /// このターンの read_file があれば開かない）。本文は会話に出さず、戻り値の
  /// reads を次の API に載せる。
  Future<
    ({
      List<CodingChatMessage> messages,
      CodingThread thread,
      List<({String path, String body})> reads,
    })
  >
  _openTopHitFiles(
    Emitter<CodingAssistState> emit, {
    required CodingAgentTools tools,
    required CodingToolLedger ledger,
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required String composerContent,
  }) async {
    const none = <({String path, String body})>[];
    if (ledger.isEmpty ||
        tools.readPathsThisTurn.isNotEmpty ||
        _composerFileBodies(composerContent).isNotEmpty) {
      return (messages: messages, thread: thread, reads: none);
    }
    final candidates = _topHitFiles(ledger, exclude: tools.hasReadPath);
    final budget = codingReadBudgetChars(
      contextSize: state.contextSize,
      charsPerToken: state.harness.charsPerToken,
      ratio: state.harness.readBudgetRatio,
    );
    final pathNote = RegExp(r'^（パス補正: .+ → .+）\n');
    final opened = <({String path, String body})>[];
    var chars = 0;
    for (final path in candidates) {
      if (_cancelRequested) break;
      if (budget != null && chars >= budget) break;
      final result = await tools.readFile(path);
      // 本文を返せたときだけ既読になる。候補や失敗の文は本文として渡さない。
      if (!tools.hasReadPath(path)) continue;
      final note = pathNote.firstMatch(result);
      final body = note == null ? result : result.substring(note.end);
      opened.add((path: path, body: body));
      chars += body.length;
    }
    if (opened.isEmpty) {
      return (messages: messages, thread: thread, reads: none);
    }
    final noteText = codingAppRetrievalNote(opened.map((file) => file.path));
    messages = [
      ...messages,
      CodingChatMessage(
        role: CodingMessageRole.tool,
        content: noteText,
        at: DateTime.now(),
        toolName: 'app_read',
      ),
    ];
    thread = thread.copyWith(messages: messages, updatedAt: DateTime.now());
    if (!emit.isDone) {
      emit(
        state.copyWith(
          thread: thread,
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            noteText,
          ),
          streamingText: '',
          agentStatusMessage: '検索でヒットしたファイルを ${opened.length} 件開きました',
        ),
      );
    }
    return (messages: messages, thread: thread, reads: opened);
  }

  void _rememberWrittenPath(String relativePath) {
    final rel = relativePath.trim().replaceAll('\\', '/');
    if (rel.isEmpty) return;
    _writtenPathsThisCycle.add(rel);
    _writtenPathsThisSet.add(rel);
  }

  /// この周期で書いたパスの当初添付を、タブかディスクの現状に置き換える。
  /// 永続メッセージは変えない。
  List<CodingChatMessage> _messagesWithFreshWrites(
    List<CodingChatMessage> messages,
  ) {
    if (_writtenPathsThisCycle.isEmpty) return messages;
    final fresh = <String, String>{};
    for (final path in _writtenPathsThisCycle) {
      final body = _bodyOfWrittenFile(path);
      if (body != null) fresh[path] = body;
    }
    if (fresh.isEmpty) return messages;
    return [
      for (final message in messages)
        if (message.role == CodingMessageRole.user &&
            message.content.contains('【開いているファイル:'))
          CodingChatMessage(
            role: message.role,
            content: CodingApiContextBuilder.replaceAttachedFileBodies(
              message.content,
              fresh,
            ),
            at: message.at,
            toolName: message.toolName,
            llmContent: message.llmContent,
            fixedPrompts: message.fixedPrompts,
            requestText: message.requestText,
            historyChips: message.historyChips,
          )
        else
          message,
    ];
  }

  String? _bodyOfWrittenFile(String relativePath) {
    final rel = relativePath.replaceAll('\\', '/');
    for (final tab in state.openTabs) {
      if (tab.relativePath.replaceAll('\\', '/') == rel) return tab.content;
    }
    final root = state.workspaceRoot;
    if (root == null) return null;
    final file = _fileAt(rel);
    if (file == null || !file.existsSync()) return null;
    try {
      return CodingTextFile.readSync(file);
    } catch (_) {
      return null;
    }
  }

  List<({String path, String body})> _composerFileBodies(String content) {
    return [
      for (final file in codingRestoreComposerAttachments(content).files)
        (path: file.relativePath.replaceAll('\\', '/'), body: file.content),
    ];
  }

  /// 自動実行で `read_file` は実行しない。名前のあったパスをアプリが1回だけ開き、
  /// 本文はチャットに出さず次の検査 API に載せる。
  Future<
    ({
      List<CodingChatMessage> messages,
      CodingThread thread,
      List<CodingProposedPatch> pending,
    })?
  >
  _supplyNamedPathsInsteadOfReadFile(
    Emitter<CodingAssistState> emit, {
    required CodingAgentTools tools,
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required List<CodingProposedPatch> pending,
    required String systemPrompt,
    required LocalLlmConnectionSettings settings,
    required bool symbolToolsReady,
    required String requestText,
    required List<CodingPromptAction> fixedPrompts,
    required String composerContent,
    required String replyText,
    required List<CodingToolCall> readCalls,
  }) async {
    final refused = [
      for (final call in readCalls)
        if (call.name == 'read_file')
          CodingChatMessage(
            role: CodingMessageRole.tool,
            content: codingAutoExecuteReadFileRefused(
              '${call.args['path'] ?? ''}',
            ),
            at: DateTime.now(),
            toolName: call.name,
          ),
    ];
    messages = [...messages, ...refused];
    if (_autoSuppliedNamedPaths) {
      thread = thread.copyWith(messages: messages, updatedAt: DateTime.now());
      if (!emit.isDone) {
        emit(
          state.copyWith(
            thread: thread,
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '（自動実行では read_file を開かないため、ここで止めました）',
            ),
            agentStatusMessage: 'read_file は開かずに止めました',
          ),
        );
      }
      return (messages: messages, thread: thread, pending: pending);
    }
    _autoSuppliedNamedPaths = true;

    final named = codingAutoExecuteNamedPaths(
      toolCalls: [
        for (final call in readCalls)
          (name: call.name, path: '${call.args['path'] ?? ''}'),
      ],
      replyText: replyText,
    );
    final attached = {
      for (final file in _composerFileBodies(composerContent)) file.path,
    };
    final fresh = codingFreshShortagePaths(
      named: named,
      opened: _verifyOpenedPaths,
      unopened: _verifyUnopenedPaths,
    );
    final opened = <({String path, String body})>[];
    final skipped = <String>[];
    for (final raw in fresh) {
      if (opened.length >= state.harness.readFilesPerBatch) {
        skipped.add(raw);
        continue;
      }
      final soft =
          CodingPathResolver.softMatchFile(
            raw,
            state.index?.relativeFiles ?? const [],
          ) ??
          raw;
      final path = soft.replaceAll('\\', '/');
      if (attached.contains(path) || tools.hasReadPath(path)) {
        skipped.add('$path（添付または既読）');
        _verifyOpenedPaths.add(path);
        continue;
      }
      final body = await tools.readFile(path);
      if (!tools.hasReadPath(path) ||
          body.contains('開いていません') ||
          body.contains('がありません')) {
        skipped.add(path);
        _verifyUnopenedPaths
          ..add(path)
          ..add(raw.replaceAll('\\', '/'));
        continue;
      }
      final note = RegExp(r'^（パス補正: .+ → .+）\n').firstMatch(body);
      _verifyOpenedPaths
        ..add(path)
        ..add(raw.replaceAll('\\', '/'));
      opened.add((
        path: path,
        body: note == null ? body : body.substring(note.end),
      ));
    }

    final note = StringBuffer()..writeln('【アプリ】自動実行では read_file を実行しません。');
    if (opened.isEmpty) {
      note.writeln('新しく開けたファイルはありません。');
    } else {
      note.writeln('次のパスをアプリが開きました。本文はチャットには出さず、次の送信に載せます。');
      for (final file in opened) {
        note.writeln('- ${file.path}');
      }
    }
    if (skipped.isNotEmpty) {
      note.writeln('開かなかったパス:');
      for (final path in skipped) {
        note.writeln('- $path');
      }
    }
    final noteText = note.toString().trimRight();
    messages = [
      ...messages,
      CodingChatMessage(
        role: CodingMessageRole.user,
        content: noteText,
        at: DateTime.now(),
      ),
    ];
    thread = thread.copyWith(messages: messages, updatedAt: DateTime.now());
    if (!emit.isDone) {
      emit(
        state.copyWith(
          thread: thread,
          pendingPatches: pending,
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            noteText,
          ),
          streamingText: '',
          agentStatusMessage: opened.isEmpty
              ? 'read_file は開かず、添付の本文で続けます'
              : '不足パスを ${opened.length} 件開きました',
        ),
      );
    }
    final instruction = codingReadStepLimitRetryMessage(
      requestText: requestText,
      alreadyRead: [
        ...attached,
        for (final file in opened) file.path,
        ...tools.readPathsThisTurn,
      ],
      fixedPrompts: fixedPrompts,
      allowUnreadReads: false,
    );
    final reply = await _requestAgentReply(
      emit,
      messages: messages,
      thread: thread,
      systemPrompt: systemPrompt,
      settings: settings,
      symbolToolsReady: symbolToolsReady,
      emptyMessage: '不足パスを開いたあとの応答が空でした',
      requestText: requestText,
      fixedPrompts: fixedPrompts,
      restoreReadPaths: CodingApiContextBuilder.readPathsToRestore(
        messages,
        requestText: requestText,
        pendingPatchPaths: _pendingPatchPaths(thread),
        readPaths: tools.readPathsThisTurn,
      ),
      deliverableInstruction: instruction,
      deliverableSystemSuffix: codingDeliverableCloseSystemSuffix,
      extraReads: [..._composerFileBodies(composerContent), ...opened],
      forbidReadFile: true,
    );
    if (reply == null) return null;
    var absorbed = await _absorbAgentReply(
      emit,
      reply: reply,
      messages: messages,
      thread: thread,
      pending: pending,
    );
    if (absorbed == null) return null;
    var latestReply = reply;
    var step = absorbed;
    final suppliedPaths = <String>[
      ...attached,
      for (final file in opened) file.path,
      ...tools.readPathsThisTurn,
    ];
    if (codingSuppliedReplyNeedsClose(
      reply: latestReply,
      toolCalls: [
        for (final call in step.toolCalls)
          (name: call.name, path: '${call.args['path'] ?? ''}'),
      ],
      fixedPrompts: fixedPrompts,
    )) {
      final retryText = codingAlreadySuppliedCloseMessage(
        requestText: requestText,
        alreadyRead: suppliedPaths,
        fixedPrompts: fixedPrompts,
      );
      messages = [
        ...step.messages,
        CodingChatMessage(
          role: CodingMessageRole.user,
          content: retryText,
          at: DateTime.now(),
        ),
      ];
      thread = step.thread.copyWith(
        messages: messages,
        updatedAt: DateTime.now(),
      );
      if (!emit.isDone) {
        emit(
          state.copyWith(
            thread: thread,
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '（不足: は開かず、完了の形だけを再指示します）\n$retryText',
            ),
            streamingText: '',
            agentStatusMessage: '不足の再要求を捨てて再指示しています',
          ),
        );
      }
      final next = await _requestAgentReply(
        emit,
        messages: messages,
        thread: thread,
        systemPrompt: systemPrompt,
        settings: settings,
        symbolToolsReady: symbolToolsReady,
        emptyMessage: '不足を破棄したあとの応答が空でした',
        requestText: requestText,
        fixedPrompts: fixedPrompts,
        restoreReadPaths: CodingApiContextBuilder.readPathsToRestore(
          messages,
          requestText: requestText,
          pendingPatchPaths: _pendingPatchPaths(thread),
          readPaths: tools.readPathsThisTurn,
        ),
        deliverableInstruction: retryText,
        deliverableSystemSuffix: codingDeliverableCloseSystemSuffix,
        extraReads: [..._composerFileBodies(composerContent), ...opened],
        forbidReadFile: true,
      );
      if (next == null) return null;
      latestReply = next;
      final closedReply = await _absorbAgentReply(
        emit,
        reply: next,
        messages: messages,
        thread: thread,
        pending: step.pending,
      );
      if (closedReply == null) return null;
      step = closedReply;
      final stillCalls = [
        for (final call in step.toolCalls)
          (name: call.name, path: '${call.args['path'] ?? ''}'),
      ];
      if (codingSuppliedReplyNeedsClose(
            reply: latestReply,
            toolCalls: stillCalls,
            fixedPrompts: fixedPrompts,
          ) &&
          !emit.isDone) {
        final stillReads =
            codingToolCallsRequestWorkspaceReads(stillCalls) ||
            codingReplyStillRequestsReads(latestReply) ||
            codingAutoExecuteNamedPaths(
              toolCalls: stillCalls,
              replyText: latestReply,
            ).isNotEmpty;
        final note = stillReads
            ? '（再指示のあとも読み取りが続いたため、ここで止めました）'
            : step.toolCalls.isNotEmpty
            ? '（再指示のあともツールが続いたため、ここで止めました）'
            : '（再指示のあとも依頼の成果物が無いため、ここで止めました）';
        emit(
          state.copyWith(
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              note,
            ),
            agentStatusMessage: stillReads || step.toolCalls.isNotEmpty
                ? '読み取りが続いたため止めました'
                : '依頼の成果物が無いため止めました',
          ),
        );
      }
    }
    return (
      messages: step.messages,
      thread: step.thread,
      pending: step.pending,
    );
  }

  /// 既読の読み直しが続いたあと、検査を返す。
  /// 自動実行では `read_file` を開かない。人が添付した本文と、このターンで
  /// アプリが開いた本文だけを検査 API に載せる。中断したときは null。
  /// [resumeLoop] は false。
  Future<
    ({
      List<CodingChatMessage> messages,
      CodingThread thread,
      List<CodingProposedPatch> pending,
      bool resumeLoop,
    })?
  >
  _completeReadLimitCheck(
    Emitter<CodingAssistState> emit, {
    required CodingAgentTools tools,
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required List<CodingProposedPatch> pending,
    required String systemPrompt,
    required LocalLlmConnectionSettings settings,
    required bool symbolToolsReady,
    required String requestText,
    required List<CodingPromptAction> fixedPrompts,
    List<({String path, String body})> attachedReads = const [],
  }) async {
    final checkText = codingReadStepLimitCheckMessage(
      tools.readPathsThisTurn,
      requestText: requestText,
      fixedPrompts: fixedPrompts,
      forbidReadFile: true,
    );
    messages = [
      ...messages,
      CodingChatMessage(
        role: CodingMessageRole.user,
        content: checkText,
        at: DateTime.now(),
      ),
    ];
    thread = thread.copyWith(messages: messages, updatedAt: DateTime.now());
    if (!emit.isDone) {
      emit(
        state.copyWith(
          thread: thread,
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            checkText,
          ),
          streamingText: '',
          agentStatusMessage: '読み取りの重複を検査しています',
        ),
      );
    }
    final reply = await _requestAgentReply(
      emit,
      messages: messages,
      thread: thread,
      systemPrompt: systemPrompt,
      settings: settings,
      symbolToolsReady: symbolToolsReady,
      emptyMessage: '読み取り検査のあとの応答が空でした',
      requestText: requestText,
      fixedPrompts: fixedPrompts,
      restoreReadPaths: CodingApiContextBuilder.readPathsToRestore(
        messages,
        requestText: requestText,
        pendingPatchPaths: _pendingPatchPaths(thread),
        readPaths: tools.readPathsThisTurn,
      ),
      deliverableInstruction: checkText,
      deliverableSystemSuffix: codingDeliverableCloseSystemSuffix,
      extraReads: attachedReads,
      forbidReadFile: true,
    );
    if (reply == null) return null;

    var absorbed = await _absorbAgentReply(
      emit,
      reply: reply,
      messages: messages,
      thread: thread,
      pending: pending,
    );
    if (absorbed == null) return null;
    var step = absorbed;
    messages = step.messages;
    thread = step.thread;
    pending = step.pending;

    var latestReply = reply;
    var closed = false;
    while (true) {
      if (codingReplyWasRepeatDiscard(latestReply)) {
        return (
          messages: messages,
          thread: thread,
          pending: pending,
          resumeLoop: false,
        );
      }
      final missesDeliverable = codingReplyMissesFixedPrompt(
        latestReply,
        fixedPrompts,
      );
      if (codingFixedPromptHasCompletionShape(fixedPrompts) &&
          !missesDeliverable) {
        return (
          messages: messages,
          thread: thread,
          pending: pending,
          resumeLoop: false,
        );
      }
      if (!codingFixedPromptHasCompletionShape(fixedPrompts) &&
          step.toolCalls.isEmpty &&
          !codingReplyStillRequestsReads(latestReply)) {
        return (
          messages: messages,
          thread: thread,
          pending: pending,
          resumeLoop: false,
        );
      }
      if (!closed) {
        closed = true;
        final retryText = codingReadStepLimitRetryMessage(
          requestText: requestText,
          alreadyRead: tools.readPathsThisTurn,
          fixedPrompts: fixedPrompts,
          allowUnreadReads: false,
        );
        messages = [
          ...messages,
          CodingChatMessage(
            role: CodingMessageRole.user,
            content: retryText,
            at: DateTime.now(),
          ),
        ];
        thread = thread.copyWith(messages: messages, updatedAt: DateTime.now());
        if (!emit.isDone) {
          emit(
            state.copyWith(
              thread: thread,
              generationTrace: _appendGenerationTrace(
                state.generationTrace,
                '（読み取りを続けず、完了の形だけを再指示します）\n$retryText',
              ),
              streamingText: '',
              agentStatusMessage: '読み取りなしで再指示しています',
            ),
          );
        }
        final next = await _requestDeliverableReadCheck(
          emit,
          messages: messages,
          thread: thread,
          systemPrompt: systemPrompt,
          settings: settings,
          symbolToolsReady: symbolToolsReady,
          requestText: requestText,
          fixedPrompts: fixedPrompts,
          tools: tools,
          instruction: retryText,
          allowUnreadReads: false,
          emptyMessage: '読み取り検査の再指示のあと、応答が空でした',
          extraReads: attachedReads,
        );
        if (next == null) return null;
        latestReply = next;
        final closedReply = await _absorbAgentReply(
          emit,
          reply: next,
          messages: messages,
          thread: thread,
          pending: pending,
        );
        if (closedReply == null) return null;
        step = closedReply;
        messages = step.messages;
        thread = step.thread;
        pending = step.pending;
        continue;
      }

      final callNames = step.toolCalls
          .map((call) => (name: call.name, path: '${call.args['path'] ?? ''}'))
          .toList();
      final stillReads =
          codingToolCallsAreRepeatReads(
            callNames,
            alreadyRead: tools.hasReadPath,
          ) ||
          codingToolCallsRequestWorkspaceReads(callNames) ||
          codingReplyStillRequestsReads(latestReply);
      if ((step.toolCalls.isNotEmpty || stillReads || missesDeliverable) &&
          !emit.isDone) {
        final note = stillReads
            ? '（再指示のあとも読み取りが続いたため、ここで止めました）'
            : step.toolCalls.isNotEmpty
            ? '（再指示のあともツールが続いたため、ここで止めました）'
            : '（再指示のあとも依頼の成果物が無いため、ここで止めました）';
        emit(
          state.copyWith(
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              note,
            ),
            agentStatusMessage: stillReads || step.toolCalls.isNotEmpty
                ? '読み取りが続いたため止めました'
                : '依頼の成果物が無いため止めました',
          ),
        );
      }
      return (
        messages: messages,
        thread: thread,
        pending: pending,
        resumeLoop: false,
      );
    }
  }

  Future<String?> _requestDeliverableReadCheck(
    Emitter<CodingAssistState> emit, {
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required String systemPrompt,
    required LocalLlmConnectionSettings settings,
    required bool symbolToolsReady,
    required String requestText,
    required List<CodingPromptAction> fixedPrompts,
    required CodingAgentTools tools,
    required String instruction,
    required bool allowUnreadReads,
    required String emptyMessage,
    List<({String path, String body})> extraReads = const [],
  }) {
    return _requestAgentReply(
      emit,
      messages: messages,
      thread: thread,
      systemPrompt: systemPrompt,
      settings: settings,
      symbolToolsReady: symbolToolsReady,
      emptyMessage: emptyMessage,
      requestText: requestText,
      fixedPrompts: fixedPrompts,
      restoreReadPaths: CodingApiContextBuilder.readPathsToRestore(
        messages,
        requestText: requestText,
        pendingPatchPaths: _pendingPatchPaths(thread),
        readPaths: tools.readPathsThisTurn,
      ),
      deliverableInstruction: instruction,
      deliverableSystemSuffix: allowUnreadReads
          ? codingDeliverableSystemSuffix
          : codingDeliverableCloseSystemSuffix,
      extraReads: extraReads,
      forbidReadFile: !allowUnreadReads,
    );
  }

  Future<String?> _requestAgentReply(
    Emitter<CodingAssistState> emit, {
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required String systemPrompt,
    required LocalLlmConnectionSettings settings,
    required bool symbolToolsReady,
    required String emptyMessage,
    String requestText = '',
    String? deliverableInstruction,
    String? deliverableSystemSuffix,
    List<CodingPromptAction> fixedPrompts = const [],
    Set<String> restoreReadPaths = const {},
    List<({String path, String body})> extraReads = const [],
    bool forbidReadFile = false,
  }) async {
    final effectiveDeliverableSuffix =
        deliverableSystemSuffix ?? codingDeliverableSystemSuffix;
    final restored = deliverableInstruction == null
        ? const <({String path, String body})>[]
        : CodingApiContextBuilder.restoredReadBodies(
            messages,
            restoreReadPaths,
          );
    final seenReads = <String>{};
    final deliverableReads = <({String path, String body})>[];
    void addRead(({String path, String body}) read) {
      final path = read.path.replaceAll('\\', '/');
      if (path.isEmpty || !seenReads.add(path)) return;
      deliverableReads.add((path: path, body: read.body));
    }

    for (final read in extraReads) {
      addRead(read);
    }
    for (final read in _turnPreloadReads) {
      addRead(read);
    }
    for (final read in restored) {
      addRead(read);
    }
    final promptRules = deliverableInstruction == null
        ? ''
        : codingAssistFixedPromptRules(
            fixedPrompts,
            omitReadFile: forbidReadFile,
            bodiesSupplied: forbidReadFile && deliverableReads.isNotEmpty,
            kind: state.index?.kind ?? CodingWorkspaceKind.generic,
            workspaceRoot: state.workspaceRoot,
          );
    final deliverableMessages = deliverableInstruction == null
        ? null
        : CodingApiContextBuilder.buildDeliverableMessages(
            requestText: requestText,
            reads: deliverableReads,
            instruction: deliverableInstruction,
            promptRules: promptRules,
            forbidReadFile: forbidReadFile,
          );
    final systemForCall = deliverableInstruction == null
        ? systemPrompt
        : '$systemPrompt\n\n$effectiveDeliverableSuffix';
    final used = deliverableMessages == null
        ? _estimateUsedTokens(
            messages: messages,
            draft: '',
            thread: thread,
            restoreReadPaths: restoreReadPaths,
          )
        : _estimateDeliverableTokens(deliverableMessages, systemForCall);
    if (deliverableMessages != null && !emit.isDone) {
      final listed = deliverableReads.map((read) => read.path).join('、');
      final notes = StringBuffer(
        listed.isEmpty
            ? '（この API はツール往復を省きます。送る既読の本文はありません）'
            : '（この API はツール往復を省きます。送る既読: $listed）',
      );
      if (promptRules.isNotEmpty) {
        final labels = [
          for (final action in fixedPrompts)
            if (action != CodingPromptAction.attachSelection) action.menuLabel,
        ];
        notes
          ..writeln()
          ..write(
            labels.isEmpty
                ? '（この API に＋の指示を足します）'
                : '（この API に＋の指示を足します: ${labels.join('、')}）',
          );
      }
      emit(
        state.copyWith(
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            notes.toString(),
          ),
        ),
      );
    }
    if (_warningFor(used) == CodingContextWarningLevel.block) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            thread: thread.copyWith(
              messages: messages,
              contextWarningLevel: CodingContextWarningLevel.block,
            ),
            usedTokens: used,
            warningLevel: CodingContextWarningLevel.block,
            isGenerating: false,
            streamingText: '',
            agentStatusMessage: 'コンテキスト上限のため停止しました',
            errorMessage: 'コンテキスト上限のため続行できません。新規会話を始めてください。',
          ),
        );
      }
      return null;
    }
    final built =
        deliverableMessages ??
        CodingApiContextBuilder.buildApiMessages(
          _messagesWithFreshWrites(messages),
          compactedSummary: thread.compactedSummary,
          compactedUpToExclusive: thread.compactedUpToExclusive,
          symbolTools: symbolToolsReady,
          autoExecute: true,
          pendingPatchPaths: _pendingPatchPaths(thread),
          harness: state.harness,
          restoreReadPaths: restoreReadPaths,
        );
    final apiMessages = _apiMessagesWithImages(
      deliverableMessages == null
          ? _withPreloadReads(built)
          : [for (final message in built) Map<String, dynamic>.from(message)],
      messages,
    );
    var lastStreamEmit = DateTime.fromMillisecondsSinceEpoch(0);
    _resetStreamGuard();
    var reply = await _localLlmClient.chatMessagesStream(
      temperature: state.harness.temperature,
      maxTokens: state.harness.maxTokens > 0 ? state.harness.maxTokens : null,
      requestTimeout: Duration(minutes: state.harness.requestTimeoutMinutes),
      maxReasoningChars: state.harness.reasoningAbortChars,
      settings: settings,
      messages: apiMessages,
      systemPrompt: systemForCall,
      isCancelled: _generationCancelled,
      onProgress: (progress) {
        _noteGenerationRepeat(progress);
        if (_repeatAbort) return;
        if (progress.partialText.isEmpty ||
            progress.phase != AiGenerationPhase.generating) {
          return;
        }
        final now = DateTime.now();
        if (now.difference(lastStreamEmit) < const Duration(milliseconds: 50)) {
          return;
        }
        lastStreamEmit = now;
        if (!emit.isDone) {
          emit(state.copyWith(streamingText: progress.partialText));
        }
      },
    );
    if (_cancelRequested) {
      _resetStreamGuard();
      final partial = reply.trim();
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: false,
            streamingText: '',
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              partial.isEmpty ? '（再生成が停止されました・応答なし）' : partial,
            ),
            agentStatusMessage: '停止しました',
          ),
        );
      }
      return null;
    }
    final settled = _settleRunawayReply(reply);
    if (settled != null) {
      reply = settled.reply;
      if (!emit.isDone) {
        emit(
          state.copyWith(
            streamingText: '',
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              settled.note,
            ),
            agentStatusMessage: settled.status,
          ),
        );
      }
    }
    if (reply.trim().isEmpty) {
      throw StateError(emptyMessage);
    }
    return reply;
  }

  Future<
    ({
      List<CodingChatMessage> messages,
      CodingThread thread,
      List<CodingProposedPatch> pending,
      List<CodingToolCall> toolCalls,
    })?
  >
  _absorbAgentReply(
    Emitter<CodingAssistState> emit, {
    required String reply,
    required List<CodingChatMessage> messages,
    required CodingThread thread,
    required List<CodingProposedPatch> pending,
  }) async {
    final parsed = CodingFenceParser.parse(reply);
    final assistantMsg = CodingChatMessage(
      role: CodingMessageRole.assistant,
      content: _assistantBubbleText(parsed),
      at: DateTime.now(),
      llmContent: reply,
    );
    messages = [...messages, assistantMsg];
    if (parsed.patches.isNotEmpty) {
      pending = CodingFenceParser.mergePatches(
        pending,
        _patchesOmittingCards(parsed.patches),
      );
      pending = await _markExistingAddFiles(pending);
    }
    final visiblePatches = pending
        .where((p) => p.status != CodingPatchStatus.rejected)
        .toList();
    thread = thread.copyWith(
      messages: messages,
      pendingPatches: visiblePatches,
      updatedAt: DateTime.now(),
    );
    if (!emit.isDone) {
      emit(
        state.copyWith(
          thread: thread,
          pendingPatches: visiblePatches,
          streamingText: '',
          generationTrace: _appendGenerationTrace(state.generationTrace, reply),
          agentStatusMessage: parsed.toolCalls.isEmpty
              ? '応答完了'
              : 'ツール実行中（${parsed.toolCalls.length}）…',
        ),
      );
    }
    if (await _observeAutoLoopAnswer(emit, rawReply: reply, parsed: parsed)) {
      return null;
    }
    return (
      messages: messages,
      thread: thread,
      pending: visiblePatches,
      toolCalls: parsed.toolCalls,
    );
  }

  Future<List<CodingChatMessage>> _executeToolBatch(
    Emitter<CodingAssistState> emit,
    CodingAgentTools tools,
    List<CodingToolCall> calls,
    List<CodingChatMessage> messages, {
    List<CodingPromptAction> fixedPrompts = const [],
    CodingToolLedger? ledger,
    List<CodingToolSkip> skipped = const [],
    bool noProgress = false,
    bool autoExecute = false,
    bool omitReadFile = false,
  }) async {
    var openedReads = 0;
    var readChars = 0;
    var batchHadRead = false;
    var batchHadSearch = false;
    final deferredReads = <String>[];
    final suppliedReads = <String>[];
    final batchLimit = state.harness.readFilesPerBatch;
    // 運用パターン X09: 1応答の読取合計を ctx 連動の予算に収める。
    final readBudget = codingReadBudgetChars(
      contextSize: state.contextSize,
      charsPerToken: state.harness.charsPerToken,
      ratio: state.harness.readBudgetRatio,
    );
    for (final call in calls) {
      if (_cancelRequested) break;
      var isNewRead = false;
      if (call.name == 'read_file') {
        batchHadRead = true;
        final pathArg = '${call.args['path'] ?? ''}'.trim();
        final supplied = tools.suppliedKey(pathArg);
        if (supplied != null) suppliedReads.add(supplied);
        final seen = pathArg.isNotEmpty && tools.hasReadPath(pathArg);
        final label = pathArg.isEmpty ? '(path 空)' : pathArg;
        final overCount = !seen && openedReads >= batchLimit;
        final overBudget =
            !seen && readBudget != null && readChars >= readBudget;
        if (overCount || overBudget) {
          deferredReads.add(label);
          messages = [
            ...messages,
            CodingChatMessage(
              role: CodingMessageRole.tool,
              content: overCount
                  ? codingReadBatchDeferredMessage(label, limit: batchLimit)
                  : codingReadBudgetDeferredMessage(label),
              at: DateTime.now(),
              toolName: call.name,
            ),
          ];
          continue;
        }
        if (!seen) {
          openedReads++;
          isNewRead = true;
        }
      }
      if (call.name != 'read_file') batchHadSearch = true;
      final before = messages.length;
      messages = await _appendExecutedTools(
        emit,
        tools,
        [call],
        messages,
        ledger: ledger,
      );
      if (isNewRead) {
        for (final added in messages.skip(before)) {
          if (added.toolName == 'read_file') readChars += added.content.length;
        }
      }
    }
    // 実行済みの呼び出しと結果の要約を返す。自動実行の作業記憶は直前の
    // ツール結果しか残さないので、自動実行では毎回まとめて渡す。
    final reportLedger =
        ledger != null &&
        (skipped.isNotEmpty ||
            (!ledger.isEmpty && (batchHadSearch || autoExecute)));
    if (reportLedger && !_cancelRequested) {
      messages = [
        ...messages,
        CodingChatMessage(
          role: CodingMessageRole.tool,
          content: ledger.report(
            skipped: skipped,
            noProgress: noProgress,
            limit: _toolCallLimit,
            // 読み取りがあるときは、続きの案内を【読み取りの報告】に任せる。
            nextHint: batchHadRead
                ? ''
                : codingToolLedgerNextHint(omitReadFile: omitReadFile),
          ),
          at: DateTime.now(),
          toolName: 'tool_ledger',
        ),
      ];
      if (skipped.isNotEmpty && !emit.isDone) {
        emit(
          state.copyWith(
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '（実行済み・重複・上限超過の呼び出し ${skipped.length} 件は実行していません）',
            ),
          ),
        );
      }
    }
    if (batchHadRead && !_cancelRequested) {
      messages = [
        ...messages,
        CodingChatMessage(
          role: CodingMessageRole.tool,
          content: codingReadBatchReport(
            [...tools.readPathsThisTurn, ...suppliedReads],
            deferred: deferredReads,
            completion: codingFixedPromptCompletion(fixedPrompts),
          ),
          at: DateTime.now(),
          toolName: 'read_batch',
        ),
      ];
    }
    return messages;
  }

  Future<List<CodingChatMessage>> _appendExecutedTools(
    Emitter<CodingAssistState> emit,
    CodingAgentTools tools,
    List<CodingToolCall> calls,
    List<CodingChatMessage> messages, {
    CodingToolLedger? ledger,
  }) async {
    for (final call in calls) {
      if (_cancelRequested) break;
      final toolPath = '${call.args['path'] ?? ''}'.trim();
      final toolLibrary =
          '${call.args['library'] ?? call.args['package'] ?? ''}'.trim();
      final toolQuery =
          '${call.args['symbol'] ?? call.args['query'] ?? call.args['pattern'] ?? ''}'
              .trim();
      final toolTarget = toolPath.isNotEmpty
          ? toolPath
          : (toolLibrary.isNotEmpty ? toolLibrary : '');
      final toolLine = toolTarget.isEmpty
          ? (toolQuery.isEmpty ? call.name : '${call.name}($toolQuery)')
          : (toolQuery.isEmpty
                ? '${call.name}($toolTarget)'
                : '${call.name}($toolTarget $toolQuery)');
      if (!emit.isDone) {
        emit(
          state.copyWith(
            generationTrace: _appendGenerationTrace(
              state.generationTrace,
              '【$toolLine】',
            ),
            agentStatusMessage: 'ツール実行中: $toolLine',
          ),
        );
      }
      final result = await tools.execute(call.name, call.args);
      ledger?.record(call, result);
      final clipped = _clipToolResult(result);
      final contentForUi = (call.name == 'read_file' && toolPath.isNotEmpty)
          ? '$toolPath\n---\n$clipped'
          : clipped;
      messages = [
        ...messages,
        CodingChatMessage(
          role: CodingMessageRole.tool,
          content: contentForUi,
          at: DateTime.now(),
          toolName: call.name,
        ),
      ];
    }
    return messages;
  }

  static String _appendGenerationTrace(String current, String chunk) {
    final prev = current.trimRight();
    final next = chunk.trimRight();
    if (next.isEmpty) return current;
    if (prev.isEmpty) return next;
    return '$prev\n\n$next';
  }

  /// 設定 ON のとき、応答完了後に pending パッチを順に自動適用する。
  Future<void> _maybeAutoApplyPendingPatches(
    Emitter<CodingAssistState> emit,
  ) async {
    bool autoApply;
    try {
      final settings = await _getConnectionSettings();
      final llm = settings.localLlm;
      emit(
        state.copyWith(
          localLlm: llm,
          strata: settings.strata,
          codingBackend: settings.codingBackend,
        ),
      );
      autoApply = llm.codingAutoApplyPatches;
    } catch (_) {
      autoApply = state.localLlm.codingAutoApplyPatches;
    }
    if (!autoApply) {
      // 手動適用: カードに「エディタに適用」が出る前に機械チェックする。
      await _precheckPendingPatches(emit);
      return;
    }

    final packagePatches = [
      for (final p in state.pendingPatches)
        if (p.status == CodingPatchStatus.pending &&
            codingPatchNeedsPackageInstall(
              relativePath: p.relativePath,
              rawDiff: p.rawDiff,
            ))
          p,
    ];
    final freshPackageIds = [
      for (final p in packagePatches)
        if (p.errorMessage != codingPackageInstallHandoffMessage) p.id,
    ];
    if (freshPackageIds.isNotEmpty) {
      _packageInstallNeeded = true;
      await _markPackageInstallCards(emit, freshPackageIds.toSet());
    }
    final packageIds = {for (final p in packagePatches) p.id};
    final updateIds = [
      for (final p in state.pendingPatches)
        if (p.status == CodingPatchStatus.pending &&
            !p.isAddFile &&
            !packageIds.contains(p.id))
          p.id,
    ];
    final addIds = [
      for (final p in state.pendingPatches)
        if (p.status == CodingPatchStatus.pending &&
            p.isAddFile &&
            !packageIds.contains(p.id))
          p.id,
    ];
    if (updateIds.isEmpty && addIds.isEmpty) return;

    emit(
      state.copyWith(
        agentStatusMessage: '変更案を自動適用中…',
        agentProgress: _progress(CodingAgentPhase.apply),
      ),
    );
    for (final id in updateIds) {
      if (_cancelRequested) break;
      await _applyPatchById(id, emit, auto: true);
    }
    for (final id in addIds) {
      if (_cancelRequested) break;
      await _approveCreateFileById(id, emit, auto: true);
    }
    await _revealCancelledAutoPatches(emit);
  }

  /// 自動適用の変更案はカードにしない。人が止めた未適用分だけ、操作できるよう戻す。
  Future<void> _revealCancelledAutoPatches(
    Emitter<CodingAssistState> emit,
  ) async {
    if (!_cancelRequested || emit.isDone) return;
    final hidden = state.pendingPatches.any(
      (p) => p.omitCard && p.status == CodingPatchStatus.pending,
    );
    if (!hidden) return;
    final pending = [
      for (final p in state.pendingPatches)
        if (p.omitCard && p.status == CodingPatchStatus.pending)
          p.copyWith(omitCard: false)
        else
          p,
    ];
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    emit(state.copyWith(pendingPatches: pending, thread: thread));
  }

  /// 自動適用を止めて人に返すとき、その案のカードを一覧へ戻す。
  Future<void> _revealPatchForHuman(
    Emitter<CodingAssistState> emit,
    String patchId,
  ) async {
    if (emit.isDone) return;
    final pending = [
      for (final p in state.pendingPatches)
        if (p.id == patchId) p.copyWith(omitCard: false) else p,
    ];
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    if (!emit.isDone) {
      emit(state.copyWith(pendingPatches: pending, thread: thread));
    }
  }

  String _assistantBubbleText(CodingFenceParseResult parsed) {
    final raw = parsed.displayText.trim();
    final text = raw.isEmpty
        ? (parsed.toolCalls.isNotEmpty ? 'ツールを実行します…' : '（応答本文なし）')
        : raw;
    if (!state.localLlm.codingAutoApplyPatches) return text;
    return CodingFenceParser.displayWithoutApplyCards(text);
  }

  List<CodingProposedPatch> _patchesOmittingCards(
    List<CodingProposedPatch> patches,
  ) {
    if (!state.localLlm.codingAutoApplyPatches) return patches;
    return [for (final patch in patches) patch.copyWith(omitCard: true)];
  }

  /// 手動適用モード。新しく出た Update カードのうち「エディタに適用」が出るものを、
  /// 書き込まずに適用できるか確かめる。NG なら Agent に **1回だけ** 再提案させる。
  /// 再提案後のカードも NG なら重ねて再提案せず、カードに理由を残して人へ返す。
  Future<void> _precheckPendingPatches(Emitter<CodingAssistState> emit) async {
    if (_cancelRequested) return;
    final ng = <CodingProposedPatch>[];
    final alreadyApplied = <CodingProposedPatch>[];
    for (final patch in state.pendingPatches) {
      if (patch.status != CodingPatchStatus.pending || patch.isAddFile) {
        continue;
      }
      if (patch.errorMessage != null) continue;
      if (!_prechecked.add(patch.id)) continue;
      if (codingPatchNeedsPackageInstall(
        relativePath: patch.relativePath,
        rawDiff: patch.rawDiff,
      )) {
        continue;
      }
      // 「N 行目に挿入」だけのカードは本文一致を使わない。
      if (CodingPatchApplier.isInsertOnlyPatch(patch) &&
          !CodingPatchApplier.hasLocatingContext(patch)) {
        continue;
      }
      final check = await _checkPatchAgainstCurrent(patch);
      if (check.applies) continue;
      if (check.alreadyApplied) {
        alreadyApplied.add(patch);
        continue;
      }
      final failure = check.failure;
      if (failure != null) _reproposeFailures[patch.id] = failure;
      ng.add(patch);
    }
    // すでに現状へ反映されている提案は、失敗にも再提案にもしない。
    await _markPatchesAlreadyApplied(emit, alreadyApplied);
    if (ng.isEmpty || _cancelRequested) return;

    final retry = <CodingProposedPatch>[];
    final giveUpIds = <String>{};
    final retryPaths = <String>{};
    for (final patch in ng) {
      final rel = patch.relativePath.replaceAll('\\', '/');
      if (_precheckRetriedPaths.contains(rel)) {
        giveUpIds.add(patch.id);
      } else {
        retry.add(patch);
        retryPaths.add(rel);
      }
    }
    _precheckRetriedPaths.addAll(retryPaths);

    if (giveUpIds.isNotEmpty) {
      const msg =
          '現状のファイルと一致しないため、適用に失敗する可能性があります。'
          '再提案は1回済みのため、これ以上自動では行いません。';
      final pending = [
        for (final x in state.pendingPatches)
          if (giveUpIds.contains(x.id)) x.copyWith(errorMessage: msg) else x,
      ];
      final thread = state.thread?.copyWith(
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      if (thread != null) await _repository.saveThread(thread);
      if (!emit.isDone) {
        emit(state.copyWith(pendingPatches: pending, thread: thread));
      }
    }
    if (retry.isNotEmpty &&
        state.harness.maxAutoReproposals > 0 &&
        !emit.isDone) {
      // 1度目に失敗したカードは自動で消す（同じファイルの未適用カードも、
      // 現状を正とした再提案で置き換わるため残さない）。
      final staleIds = <String>{
        for (final x in state.pendingPatches)
          if (x.status == CodingPatchStatus.pending &&
              !x.isAddFile &&
              retryPaths.contains(x.relativePath.replaceAll('\\', '/')))
            x.id,
      };
      final cleaned = [
        for (final x in state.pendingPatches)
          if (!staleIds.contains(x.id)) x,
      ];
      final cleanedThread = state.thread?.copyWith(
        pendingPatches: cleaned,
        updatedAt: DateTime.now(),
      );
      if (cleanedThread != null) await _repository.saveThread(cleanedThread);
      if (emit.isDone) return;
      emit(
        state.copyWith(
          pendingPatches: cleaned,
          thread: cleanedThread,
          agentStatusMessage: '事前チェック: 現状と不一致のため再提案（1回のみ）',
          generationTrace: _appendGenerationTrace(
            state.generationTrace,
            '（適用前チェックで不一致: ${retry.map((x) => x.relativePath).join(', ')}。1回だけ再提案します）',
          ),
        ),
      );
      // 生成中なのでキューに入り、ターン終了後にまとめて再提案される。
      await _startReproposeFromCurrent(emit, retry);
    }
  }

  /// 手動「エディタに適用」と同じ基準（タブ→ディスク）で、書き込まずに適用可否を見る。
  ///
  /// 適用できないときは、すでに現状へ反映済みか（[alreadyApplied]）と、
  /// 失敗の理由（[failure]）も返す。
  Future<({bool applies, bool alreadyApplied, CodingPatchFailure? failure})>
  _checkPatchAgainstCurrent(CodingProposedPatch patch) async {
    const ok = (applies: true, alreadyApplied: false, failure: null);
    final root = state.workspaceRoot;
    if (root == null) return ok;
    final rel = _normalizeWorkspacePath(patch.relativePath);
    if (rel.isEmpty) return ok;
    final working = rel == patch.relativePath
        ? patch
        : patch.copyWith(relativePath: rel);
    bool applies(String base) =>
        CodingPatchApplier.applyDetailed(
          baseContent: base,
          patch: working,
        ).status ==
        CodingPatchApplyStatus.applied;

    final open = state.openTabs
        .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
        .firstOrNull;
    // 試した本文。先頭が理由の調べ先（タブ、無ければディスク）。
    final bases = <String>[];
    if (open != null) {
      if (applies(open.content)) return ok;
      bases.add(open.content);
    }

    final file = _fileAt(rel);
    if (file != null && await file.exists()) {
      try {
        final disk = await CodingTextFile.read(file);
        if (open == null || disk != open.content) {
          if (applies(disk)) return ok;
          bases.add(disk);
        }
      } catch (_) {
        // 読めないときは判断できないので止めない
        return ok;
      }
    } else if (open == null) {
      if (applies('')) return ok;
      bases.add('');
    }

    return (
      applies: false,
      alreadyApplied: bases.any(
        (b) =>
            CodingPatchApplier.isAlreadyApplied(baseContent: b, patch: working),
      ),
      failure: bases.isEmpty
          ? null
          : CodingPatchApplier.diagnoseFailure(
              baseContent: bases.first,
              patch: working,
            ),
    );
  }

  /// 現状にすでに反映されている提案は、失敗にも再提案にもせず、適用済みとして閉じる。
  Future<void> _markPatchesAlreadyApplied(
    Emitter<CodingAssistState> emit,
    List<CodingProposedPatch> patches, {
    bool hideCard = false,
  }) async {
    if (patches.isEmpty) return;
    var pending = state.pendingPatches;
    for (final patch in patches) {
      pending = _withPatchStatus(
        pending,
        patch.id,
        CodingPatchStatus.applied,
        omitCard: hideCard ? true : null,
      );
    }
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    if (emit.isDone) return;
    final paths = {for (final p in patches) p.relativePath}.join(', ');
    emit(
      state.copyWith(
        pendingPatches: pending,
        thread: thread,
        agentStatusMessage: '現状に反映済み（適用不要）: $paths',
        generationTrace: _appendGenerationTrace(
          state.generationTrace,
          '（現状にすでに反映されているため、適用不要として閉じました: $paths）',
        ),
        clearError: true,
      ),
    );
  }

  /// pubspec.yaml のパッケージ行は自動で書かない。カードに理由を残す。
  Future<void> _markPackageInstallCards(
    Emitter<CodingAssistState> emit,
    Set<String> patchIds,
  ) async {
    const msg = codingPackageInstallHandoffMessage;
    final pending = [
      for (final p in state.pendingPatches)
        if (patchIds.contains(p.id))
          p.copyWith(errorMessage: msg, omitCard: false)
        else
          p,
    ];
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) {
      await _repository.saveThread(thread);
    }
    if (!emit.isDone) {
      emit(
        state.copyWith(
          pendingPatches: pending,
          thread: thread,
          agentStatusMessage: 'パッケージ追加は人手で行ってください',
        ),
      );
    }
  }

  /// 再提案が終わったあとの Flutter 自動検証。人の送信でセット数は 0 に戻してある。
  Future<void> _maybeContinueFlutterVerify(
    Emitter<CodingAssistState> emit,
  ) async {
    if (_flutterVerifyReportTurn || _cancelRequested || emit.isDone) return;
    final root = state.workspaceRoot;
    if (root == null) return;

    final gate = CodingFlutterVerifyPolicy.decide(
      _verifyInput(phase: CodingFlutterVerifyPhase.afterTurn),
    );
    switch (gate.action) {
      case CodingFlutterVerifyAction.skip:
      case CodingFlutterVerifyAction.runTest:
      case CodingFlutterVerifyAction.startFix:
      case CodingFlutterVerifyAction.success:
        return;
      case CodingFlutterVerifyAction.stopKeepAuto:
        await _finishFlutterVerify(emit, decision: gate);
        return;
      case CodingFlutterVerifyAction.runAnalyze:
        break;
    }
    final target = _verifyWorkingDirectory();
    if (target == null) return;
    await _runVerifyCommands(emit, target);
  }

  /// 自動検証を走らせるフォルダ。異種だけの変更では null。
  String? _verifyWorkingDirectory() {
    final anchor = state.workspaceRoot;
    if (anchor == null) return null;
    final folders = state.workspaceFolders;
    if (folders.length <= 1) return anchor;
    if (_writtenPathsThisCycle.isEmpty) return anchor;
    final base = folders.first.kind;
    bool touched(CodingWorkspaceFolder folder) {
      for (final path in _writtenPathsThisCycle) {
        final located = CodingWorkspaceSession.resolveLocation(
          folders: folders,
          workspacePath: path,
        );
        if (located != null &&
            CodingWorkspaceSession.compareKey(located.rootPath) ==
                CodingWorkspaceSession.compareKey(folder.rootPath)) {
          return true;
        }
      }
      return false;
    }

    if (folders.first.kind == base && touched(folders.first)) {
      return folders.first.rootPath;
    }
    for (final folder in folders) {
      if (folder.kind == base && touched(folder)) return folder.rootPath;
    }
    return null;
  }

  Future<void> _runVerifyCommands(
    Emitter<CodingAssistState> emit,
    String root,
  ) async {
    if (state.index?.kind == CodingWorkspaceKind.swiftXcode) {
      await _runSwiftBuildVerify(emit, root);
      return;
    }
    await _runFlutterVerifyCommands(emit, root);
  }

  CodingFlutterVerifyInput _verifyInput({
    required CodingFlutterVerifyPhase phase,
    int? exitCode,
    bool timedOut = false,
    bool launchFailed = false,
    String? commandLog,
  }) {
    final pendingAdd = state.pendingPatches.any(
      (p) => p.isAddFile && p.status == CodingPatchStatus.pending,
    );
    final kind = state.index?.kind ?? CodingWorkspaceKind.generic;
    final swift = kind == CodingWorkspaceKind.swiftXcode;
    return CodingFlutterVerifyInput(
      phase: phase,
      kind: kind,
      autoApplyEnabled: state.localLlm.codingAutoApplyPatches,
      updatesAppliedThisCycle: _updatesAppliedThisCycle,
      updatesAppliedThisSet: _updatesAppliedThisSet,
      pendingAdd: pendingAdd,
      setsUsed: _verifyFixSetsUsed,
      maxSets: state.harness.maxVerifySets,
      exitCode: exitCode,
      timedOut: timedOut,
      launchFailed: launchFailed,
      verifyRequested: _flutterVerifyRequested,
      packageInstallNeeded: swift
          ? false
          : (_packageInstallNeeded ||
                codingLogNeedsPackageInstall(commandLog ?? '')),
      documentOnly: _documentOnlyTurn,
      buildOnly: swift,
    );
  }

  /// Xcode / Swift の前段ビルド。テストは走らせない。
  Future<void> _runSwiftBuildVerify(
    Emitter<CodingAssistState> emit,
    String root,
  ) async {
    if (!Platform.isMacOS) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: const CodingFlutterVerifyResult(
          commandLabel: 'xcodebuild build',
          launchFailed: true,
          launchError: 'Xcode のビルドは macOS だけで実行します',
        ),
      );
      return;
    }
    final toolchain = await SourceKitToolchain.resolve();
    if (toolchain == null) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: const CodingFlutterVerifyResult(
          commandLabel: 'xcodebuild build',
          launchFailed: true,
          launchError: 'xcode-select で Xcode を選んでください',
        ),
      );
      return;
    }
    final plan = inspectSwiftWorkspaceRoot(root);
    if (!plan.usesXcode && plan.kind != CodingSwiftRootKind.swiftPackage) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: CodingFlutterVerifyResult(
          commandLabel: 'xcodebuild build',
          launchFailed: true,
          launchError:
              plan.message ??
              'ルートに .xcodeproj / .xcworkspace / Package.swift がありません',
        ),
      );
      return;
    }

    final timeout = Duration(minutes: state.harness.analyzeTimeoutMinutes);
    final logMax = state.harness.verifyLogMaxChars;
    String prepare(String raw) => codingXcodeBuildLog(raw, workspaceRoot: root);

    if (plan.kind == CodingSwiftRootKind.swiftPackage) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: true,
            agentStatusMessage: '検証中: swift build',
            agentProgress: _progress(CodingAgentPhase.analyze),
          ),
        );
      }
      final result = await _flutterVerify.command(
        executable: 'swift',
        args: codingSwiftPackageBuildArgs,
        workingDirectory: root,
        commandLabel: 'swift build',
        isCancelled: () => _cancelRequested,
        environment: toolchain.environment,
        prepareLog: prepare,
        timeout: timeout,
        logMaxChars: logMax,
      );
      if (await _abortVerifyIfCancelled(emit, result)) return;
      final decision = CodingFlutterVerifyPolicy.decide(
        _verifyInput(
          phase: CodingFlutterVerifyPhase.afterAnalyze,
          exitCode: result.exitCode,
          timedOut: result.timedOut,
          launchFailed: result.launchFailed,
          commandLog: result.log,
        ),
      );
      await _handleFlutterCommandDecision(
        emit,
        decision: decision,
        result: result,
        flutterBin: 'swift',
        root: root,
      );
      return;
    }

    final store = CodingXcodeSelectionStore();
    final names = await loadXcodeSchemeNames(
      toolchain: toolchain,
      workspaceRoot: root,
      plan: plan,
    );
    final scheme = codingSwiftPickScheme(
      schemes: names ?? const [],
      preferred: await store.readScheme(root),
      containerName: plan.containerName,
    );
    if (scheme == null) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: const CodingFlutterVerifyResult(
          commandLabel: 'xcodebuild build',
          launchFailed: true,
          launchError: 'スキームがありません',
        ),
      );
      return;
    }
    await store.writeScheme(root, scheme);
    final hint = await _xcodePlatformHint(root, plan, scheme);
    final destinations = codingSwiftDestinationCandidates(hint);
    final workspace = plan.kind == CodingSwiftRootKind.xcodeWorkspace;
    if (!emit.isDone) {
      emit(
        state.copyWith(
          isGenerating: true,
          agentStatusMessage: '検証中: xcodebuild build（$scheme）',
          agentProgress: _progress(CodingAgentPhase.analyze),
        ),
      );
    }
    CodingFlutterVerifyResult? result;
    for (final destination in destinations) {
      result = await _flutterVerify.command(
        executable: toolchain.xcodebuild,
        args: codingXcodeBuildArgs(
          workspace: workspace,
          containerName: plan.containerName!,
          scheme: scheme,
          destination: destination,
        ),
        workingDirectory: root,
        commandLabel: 'xcodebuild build',
        isCancelled: () => _cancelRequested,
        environment: toolchain.environment,
        prepareLog: prepare,
        timeout: timeout,
        logMaxChars: logMax,
      );
      if (result.cancelled || result.launchFailed || result.timedOut) break;
      if (result.exitCode == 0) break;
      if (!codingXcodeBuildDestinationRejected(result.log)) break;
    }
    final built = result!;
    if (await _abortVerifyIfCancelled(emit, built)) return;
    final decision = CodingFlutterVerifyPolicy.decide(
      _verifyInput(
        phase: CodingFlutterVerifyPhase.afterAnalyze,
        exitCode: built.exitCode,
        timedOut: built.timedOut,
        launchFailed: built.launchFailed,
        commandLog: built.log,
      ),
    );
    await _handleFlutterCommandDecision(
      emit,
      decision: decision,
      result: built,
      flutterBin: toolchain.xcodebuild,
      root: root,
    );
  }

  Future<String?> _xcodePlatformHint(
    String root,
    CodingSwiftRootPlan plan,
    String scheme,
  ) async {
    final name = plan.containerName;
    if (name == null) return null;
    try {
      if (plan.kind == CodingSwiftRootKind.xcodeProject) {
        return await File(p.join(root, name, 'project.pbxproj')).readAsString();
      }
      final xml = await File(
        p.join(root, name, 'contents.xcworkspacedata'),
      ).readAsString();
      final projectRel = codingXcworkspaceProjectRef(xml: xml, scheme: scheme);
      if (projectRel == null) return null;
      return await File(
        p.join(root, projectRel, 'project.pbxproj'),
      ).readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<void> _runFlutterVerifyCommands(
    Emitter<CodingAssistState> emit,
    String root,
  ) async {
    final String? flutterBin;
    try {
      final settings = await _getConnectionSettings();
      flutterBin = await FlutterSdkResolver.resolveFlutterExecutable(
        settings.dartSdkPath,
      );
    } catch (e) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: CodingFlutterVerifyResult(
          commandLabel: 'flutter',
          launchFailed: true,
          launchError: '$e',
        ),
      );
      return;
    }
    if (flutterBin == null) {
      await _finishFlutterVerify(
        emit,
        decision: const CodingFlutterVerifyDecision(
          CodingFlutterVerifyAction.stopKeepAuto,
          CodingFlutterVerifyStopReason.launchFailed,
        ),
        result: const CodingFlutterVerifyResult(
          commandLabel: 'flutter',
          launchFailed: true,
          launchError: 'flutter が見つかりません',
        ),
      );
      return;
    }

    if (!emit.isDone) {
      emit(
        state.copyWith(
          isGenerating: true,
          agentStatusMessage: '検証中: flutter analyze',
          agentProgress: _progress(CodingAgentPhase.analyze),
        ),
      );
    }
    final analyze = await _flutterVerify.analyze(
      flutterExecutable: flutterBin,
      workingDirectory: root,
      isCancelled: () => _cancelRequested,
      timeout: Duration(minutes: state.harness.analyzeTimeoutMinutes),
      logMaxChars: state.harness.verifyLogMaxChars,
    );
    if (await _abortVerifyIfCancelled(emit, analyze)) return;
    final afterAnalyze = CodingFlutterVerifyPolicy.decide(
      _verifyInput(
        phase: CodingFlutterVerifyPhase.afterAnalyze,
        exitCode: analyze.exitCode,
        timedOut: analyze.timedOut,
        launchFailed: analyze.launchFailed,
        commandLog: analyze.log,
      ),
    );
    await _handleFlutterCommandDecision(
      emit,
      decision: afterAnalyze,
      result: analyze,
      flutterBin: flutterBin,
      root: root,
    );
  }

  Future<void> _handleFlutterCommandDecision(
    Emitter<CodingAssistState> emit, {
    required CodingFlutterVerifyDecision decision,
    required CodingFlutterVerifyResult result,
    required String flutterBin,
    required String root,
    CodingFlutterVerifyResult? analyzeResult,
  }) async {
    switch (decision.action) {
      case CodingFlutterVerifyAction.runTest:
        if (!emit.isDone) {
          emit(
            state.copyWith(
              isGenerating: true,
              agentStatusMessage: '検証中: flutter test',
              agentProgress: _progress(CodingAgentPhase.test),
            ),
          );
        }
        final testResult = await _flutterVerify.test(
          flutterExecutable: flutterBin,
          workingDirectory: root,
          isCancelled: () => _cancelRequested,
          timeout: Duration(minutes: state.harness.testTimeoutMinutes),
          logMaxChars: state.harness.verifyLogMaxChars,
        );
        if (await _abortVerifyIfCancelled(emit, testResult)) return;
        final afterTest = CodingFlutterVerifyPolicy.decide(
          _verifyInput(
            phase: CodingFlutterVerifyPhase.afterTest,
            exitCode: testResult.exitCode,
            timedOut: testResult.timedOut,
            launchFailed: testResult.launchFailed,
            commandLog: testResult.log,
          ),
        );
        await _handleFlutterCommandDecision(
          emit,
          decision: afterTest,
          result: testResult,
          flutterBin: flutterBin,
          root: root,
          analyzeResult: result,
        );
        return;
      case CodingFlutterVerifyAction.startFix:
        if (await _observeAutoLoopCommand(emit, result)) return;
        await _beginVerifyFixTurn(emit, result);
        return;
      case CodingFlutterVerifyAction.success:
      case CodingFlutterVerifyAction.stopKeepAuto:
        await _finishFlutterVerify(
          emit,
          decision: decision,
          result: result,
          analyzeResult: analyzeResult,
        );
        return;
      case CodingFlutterVerifyAction.skip:
      case CodingFlutterVerifyAction.runAnalyze:
        return;
    }
  }

  Future<bool> _abortVerifyIfCancelled(
    Emitter<CodingAssistState> emit,
    CodingFlutterVerifyResult result,
  ) async {
    if (!_cancelRequested && !result.cancelled) return false;
    if (!emit.isDone) {
      emit(state.copyWith(isGenerating: false, agentStatusMessage: '停止しました'));
    }
    return true;
  }

  /// 同じ回答なら true。呼び出し元はツール実行も検証も続けない。
  Future<bool> _observeAutoLoopAnswer(
    Emitter<CodingAssistState> emit, {
    required String rawReply,
    required CodingFenceParseResult parsed,
  }) async {
    if (!state.localLlm.codingAutoApplyPatches || _flutterVerifyReportTurn) {
      return false;
    }
    final current = CodingAutoLoop.answerExecution(
      rawReply: rawReply,
      toolCalls: parsed.toolCalls,
      patches: parsed.patches,
      displayText: parsed.displayText,
      minProseChars: state.harness.minProseChars,
      bodyMaxChars: state.harness.loopBodyMaxChars,
    );
    if (current == null) return false;
    // 直前だけでなく、この周期で既に出た回答とも比べる（A → B → A の行き来）。
    final observation = CodingAutoLoop.observe(
      relocationsUsed: _autoLoopRelocations,
      previous: _lastAutoAnswer,
      current: current,
      maxRelocations: state.harness.maxLoopRelocations,
      seenBefore: _failureMemory.sawAnswer(current.signature),
    );
    _failureMemory.rememberAnswer(current.signature);
    _lastAutoAnswer = observation.memory;
    if (observation.action == CodingAutoLoopAction.remember) return false;
    await _handleRepeatedExecution(emit, observation);
    return true;
  }

  /// 同じ失敗ログなら true。修正ターンは始めない。
  Future<bool> _observeAutoLoopCommand(
    Emitter<CodingAssistState> emit,
    CodingFlutterVerifyResult result,
  ) async {
    if (!state.localLlm.codingAutoApplyPatches || _cancelRequested) {
      return false;
    }
    final current = CodingAutoLoop.failedCommandExecution(
      commandLabel: result.commandLabel,
      log: result.log,
      minCommandChars: state.harness.minCommandChars,
      bodyMaxChars: state.harness.loopBodyMaxChars,
    );
    if (current == null) return false;
    // 直前だけでなく、この周期で既に出た失敗ログとも比べる（修正が行き来している）。
    final observation = CodingAutoLoop.observe(
      relocationsUsed: _autoLoopRelocations,
      previous: _lastAutoCommand,
      current: current,
      maxRelocations: state.harness.maxLoopRelocations,
      seenBefore: _failureMemory.sawCommand(current.signature),
    );
    _failureMemory.rememberCommand(current.signature);
    _lastAutoCommand = observation.memory;
    if (observation.action == CodingAutoLoopAction.remember) return false;
    await _handleRepeatedExecution(emit, observation);
    return true;
  }

  Future<void> _handleRepeatedExecution(
    Emitter<CodingAssistState> emit,
    CodingAutoLoopObservation observation,
  ) async {
    if (_cancelRequested || emit.isDone) return;
    if (observation.action == CodingAutoLoopAction.stopAuto) {
      await _stopAutoRunForRepeatedExecution(emit);
      return;
    }
    await _relocateAutoLoopConversation(
      emit,
      lastBody: observation.previous?.body ?? '',
      currentBody: observation.current?.body ?? '',
    );
  }

  /// 今の会話は残し、最後の実行と今の実行だけを載せた新規会話で続ける。
  Future<void> _relocateAutoLoopConversation(
    Emitter<CodingAssistState> emit, {
    required String lastBody,
    required String currentBody,
  }) async {
    final root = state.workspaceRoot;
    final existing = state.thread;
    if (root == null || existing == null) {
      if (!emit.isDone) {
        emit(
          state.copyWith(isGenerating: false, errorMessage: '新しい会話へ移せませんでした'),
        );
      }
      return;
    }
    try {
      await _repository.saveThread(existing);
    } catch (e) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: false,
            errorMessage: '会話を保存できませんでした: $e',
          ),
        );
      }
      return;
    }
    final thread = CodingThread(
      id: const Uuid().v4(),
      title: CodingThread.placeholderTitle,
      workspaceRootPath: root,
      messages: const [],
      updatedAt: DateTime.now(),
    );
    try {
      await _repository.saveThread(thread);
    } catch (e) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: false,
            errorMessage: '新しい会話を作れませんでした: $e',
          ),
        );
      }
      return;
    }
    final summaries = await _repository.listSummaries();
    if (emit.isDone) return;
    emit(
      state.copyWith(
        thread: thread,
        pendingPatches: const [],
        screenDesignCards: const [],
        clearScreenDesignQuestion: true,
        isGenerating: false,
        streamingText: '',
        threadSummaries: summaries,
        isHistoryOpen: false,
        isEditingLastUser: false,
        clearError: true,
        agentStatusMessage: '同じ実行が繰り返されたため、新しい会話で続けます',
      ),
    );
    _autoLoopRelocations += 1;
    await _runAgentTurn(
      emit,
      userText: codingAssistAutoLoopContinuePrompt(
        lastBody: lastBody,
        currentBody: currentBody,
      ),
      clearDraft: false,
      honorEditLastUser: false,
    );
  }

  /// 2回目の同一実行。新規会話には移さず、この実行だけ止める。自動実行は OFF にしない。
  Future<void> _stopAutoRunForRepeatedExecution(
    Emitter<CodingAssistState> emit,
  ) async {
    _lastAutoAnswer = null;
    _lastAutoCommand = null;
    await _appendAssistantNotice(
      emit,
      '同じ実行が2回繰り返されたため、ここで止めました。自動実行は ON のままです。\n\n'
      '${codingRepeatedStopNextStepsText()}',
      status: '同じ実行の繰り返しで止めました',
      localLlm: state.localLlm,
    );
  }

  Future<void> _beginVerifyFixTurn(
    Emitter<CodingAssistState> emit,
    CodingFlutterVerifyResult result,
  ) async {
    if (_cancelRequested || emit.isDone) {
      await _abortVerifyIfCancelled(
        emit,
        const CodingFlutterVerifyResult(
          commandLabel: 'flutter',
          cancelled: true,
        ),
      );
      return;
    }
    _verifyFixSetsUsed += 1;
    _updatesAppliedThisSet = 0;
    final setNumber = _verifyFixSetsUsed;
    final preload = await _preloadVerifyFixBodies(result.log);
    // 前の修正ターンは作業記憶に残らない。前回どこを直して何が直らなかったかを
    // 毎回渡し、同じ直し方をもう一度出させない。
    final changedSinceLastFailure = _writtenPathsThisSet.toList()..sort();
    final history = _failureMemory.verifyHistoryNote(
      commandLabel: result.commandLabel,
      log: result.log,
      changedPaths: changedSinceLastFailure,
    );
    _failureMemory.noteVerifyFailure(
      commandLabel: result.commandLabel,
      log: result.log,
      changedPaths: changedSinceLastFailure,
    );
    _writtenPathsThisSet.clear();

    // A2: 失敗駆動の事例検索（ベストエフォート。失敗しても再修正は続ける）。
    final webEvidence = await _fetchFailDrivenWebEvidence(emit, result.log);

    final prompt = codingAssistAutoVerifyFixPrompt(
      setNumber: setNumber,
      maxSets: state.harness.maxVerifySets,
      commandLabel: result.commandLabel,
      log: result.log,
      bodiesSupplied: preload.isNotEmpty,
      history: history,
      webEvidence: webEvidence,
    );
    if (!emit.isDone) {
      final notes = <String>[];
      if (_writtenPathsThisCycle.isNotEmpty) {
        notes.add(
          '（書いたファイルの添付は捨て、現状を読み直して続けます）\n'
          '${_writtenPathsThisCycle.map((path) => '- $path').join('\n')}',
        );
      }
      if (preload.isNotEmpty) {
        notes.add(
          '（検証の修正で先に渡す本文）\n'
          '${preload.map((file) => '- ${file.path}').join('\n')}',
        );
      }
      if (webEvidence.trim().isNotEmpty && webEvidence.contains('【失敗駆動の事例検索')) {
        notes.add('（失敗駆動の事例検索を修正依頼に添付）');
      }
      final reread = notes.join('\n');
      emit(
        state.copyWith(
          isGenerating: false,
          agentStatusMessage: '自動修正 $setNumber/${state.harness.maxVerifySets}',
          generationTrace: reread.isEmpty
              ? state.generationTrace
              : _appendGenerationTrace(state.generationTrace, reread),
        ),
      );
    }
    await _runAgentTurn(
      emit,
      userText: prompt,
      clearDraft: false,
      honorEditLastUser: false,
      fixedPrompts: const [CodingPromptAction.errorAnalyze],
      preloadReads: preload,
      failContext: true,
    );
  }

  /// Patch が外部パッケージに無い API を使っていないか（ローカル依存で判定できたものだけ）。
  Future<List<CodingRegistryApiResult>> _registryApiGuardMisses(
    String workspaceRoot,
    List<CodingProposedPatch> patches,
  ) async {
    final text = StringBuffer();
    for (final patch in patches) {
      text
        ..writeln(patch.rawDiff)
        ..writeln(patch.newSnippet ?? '');
    }
    final suspects = codingExtractRegistryApiSuspects(text.toString());
    if (suspects.isEmpty) return const [];

    final checker = CodingRegistryApiChecker(workspaceRoot: workspaceRoot);
    final misses = <CodingRegistryApiResult>[];
    final seen = <String>{};
    for (final s in suspects.take(4)) {
      final key = '${s.library}::${s.symbol}';
      if (!seen.add(key)) continue;
      try {
        final result = await checker.check(
          library: s.library,
          symbol: s.symbol,
        );
        // ローカル公開面で明確に無いときだけ弾く（unknown は通す）。
        if (result.isNotFound && result.source.startsWith('local:')) {
          misses.add(result);
        }
      } catch (_) {
        // ガード失敗は無視してカードを通す。
      }
      if (misses.length >= 3) break;
    }
    return misses;
  }

  /// 検証失敗ログから正規化クエリで許可リスト検索し、再修正用の根拠文を返す。
  Future<String> _fetchFailDrivenWebEvidence(
    Emitter<CodingAssistState> emit,
    String log,
  ) async {
    final caps = _retrieveCapabilities(failContext: true);
    if (!caps.failDrivenActive || !caps.community) {
      return '';
    }
    final queries = codingFailDrivenSearchQueries(log);
    if (queries.isEmpty) {
      return codingFailDrivenSkippedNote('検索語を作れなかった');
    }
    if (!emit.isDone) {
      emit(state.copyWith(agentStatusMessage: '失敗事例を検索中…'));
    }
    final fetcher = CodingCommunitySearchFetcher();
    final hits = <({String query, String result})>[];
    try {
      for (final query in queries) {
        if (_cancelRequested || emit.isDone) break;
        try {
          final result = await fetcher.search(query: query);
          hits.add((query: query, result: result));
        } catch (e) {
          hits.add((query: query, result: '取得失敗: $e\nローカル調査で続行してください。'));
        }
      }
    } finally {
      // Client は fetcher 内で都度生成。特に close 不要。
    }
    if (hits.isEmpty) {
      return codingFailDrivenSkippedNote('検索結果が空');
    }
    return codingFailDrivenEvidenceBlock(hits: hits);
  }

  Future<void> _finishFlutterVerify(
    Emitter<CodingAssistState> emit, {
    required CodingFlutterVerifyDecision decision,
    CodingFlutterVerifyResult? result,
    CodingFlutterVerifyResult? analyzeResult,
  }) async {
    final llm = state.localLlm;
    if (decision.action == CodingFlutterVerifyAction.success) {
      _resetFlutterVerifyCycle();
    }
    final status = _verifyStatusMessage(decision);
    if (await _reportFlutterVerify(
      emit,
      decision: decision,
      result: result,
      analyzeResult: analyzeResult,
      localLlm: llm,
      status: status,
    )) {
      // Agent の報告は原因の説明が中心。次の手段はアプリが決めた文面で必ず添える。
      final next = _verifyNextStepsText(decision, result);
      if (next.isNotEmpty && !_cancelRequested && !emit.isDone) {
        await _appendAssistantNotice(emit, next, status: status, localLlm: llm);
      }
      return;
    }
    await _appendAssistantNotice(
      emit,
      _verifyNoticeText(decision, result),
      status: status,
      localLlm: llm,
    );
  }

  /// コマンド結果があるとき、Agent に検証レポートを書かせる。
  /// 報告できたとき true。短い通知に戻すときは false。
  Future<bool> _reportFlutterVerify(
    Emitter<CodingAssistState> emit, {
    required CodingFlutterVerifyDecision decision,
    required CodingFlutterVerifyResult? result,
    required CodingFlutterVerifyResult? analyzeResult,
    required LocalLlmConnectionSettings localLlm,
    required String status,
  }) async {
    if (!_shouldAskVerifyReport(decision, result)) return false;
    if (!state.isAgentLlmUsable || state.thread == null) return false;
    if (emit.isDone) return true;
    emit(
      state.copyWith(
        isGenerating: false,
        localLlm: localLlm,
        agentStatusMessage: '検証結果を報告中',
      ),
    );
    final commands =
        <({String label, int? exitCode, bool timedOut, String log})>[
          if (analyzeResult != null) _verifyReportCommand(analyzeResult),
          if (analyzeResult?.commandLabel != result!.commandLabel)
            _verifyReportCommand(result),
        ];
    _flutterVerifyReportTurn = true;
    try {
      await _runAgentTurn(
        emit,
        userText: codingAssistFlutterVerifyReportPrompt(
          passed: decision.action == CodingFlutterVerifyAction.success,
          commands: commands,
        ),
        clearDraft: false,
        honorEditLastUser: false,
      );
    } finally {
      _flutterVerifyReportTurn = false;
    }
    if (_cancelRequested || emit.isDone) return true;
    if (state.agentStatusMessage == '生成失敗') return false;
    emit(state.copyWith(isGenerating: false, agentStatusMessage: status));
    return true;
  }

  bool _shouldAskVerifyReport(
    CodingFlutterVerifyDecision decision,
    CodingFlutterVerifyResult? result,
  ) {
    if (result == null) return false;
    if (decision.action == CodingFlutterVerifyAction.success) return true;
    return switch (decision.reason) {
      CodingFlutterVerifyStopReason.verifyOnlyFailed ||
      CodingFlutterVerifyStopReason.setsExhausted ||
      CodingFlutterVerifyStopReason.timedOut ||
      CodingFlutterVerifyStopReason.noUpdateApplied => true,
      _ => false,
    };
  }

  ({String label, int? exitCode, bool timedOut, String log})
  _verifyReportCommand(CodingFlutterVerifyResult result) {
    return (
      label: result.commandLabel,
      exitCode: result.exitCode,
      timedOut: result.timedOut,
      log: result.log,
    );
  }

  Future<void> _appendAssistantNotice(
    Emitter<CodingAssistState> emit,
    String text, {
    required String status,
    required LocalLlmConnectionSettings localLlm,
  }) async {
    final thread = state.thread;
    if (thread == null) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: false,
            localLlm: localLlm,
            agentStatusMessage: status,
          ),
        );
      }
      return;
    }
    final next = thread.copyWith(
      messages: [
        ...thread.messages,
        CodingChatMessage(
          role: CodingMessageRole.assistant,
          content: text,
          at: DateTime.now(),
        ),
      ],
      updatedAt: DateTime.now(),
    );
    try {
      await _repository.saveThread(next);
    } catch (e) {
      if (!emit.isDone) {
        emit(
          state.copyWith(
            isGenerating: false,
            localLlm: localLlm,
            errorMessage: '検証結果を保存できませんでした: $e',
            agentStatusMessage: status,
          ),
        );
      }
      return;
    }
    final summaries = await _repository.listSummaries();
    final used = _estimateUsedTokens(
      messages: next.messages,
      draft: state.draft,
      thread: next,
    );
    var warn = _warningFor(used);
    if (next.compactedSummary != null &&
        warn != CodingContextWarningLevel.block) {
      warn = CodingContextWarningLevel.compacted;
    }
    if (!emit.isDone) {
      emit(
        state.copyWith(
          isGenerating: false,
          streamingText: '',
          thread: next,
          threadSummaries: summaries,
          localLlm: localLlm,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage: status,
        ),
      );
    }
  }

  String _verifyStatusMessage(CodingFlutterVerifyDecision decision) {
    return switch (decision.action) {
      CodingFlutterVerifyAction.success => '検証成功',
      CodingFlutterVerifyAction.stopKeepAuto => switch (decision.reason) {
        CodingFlutterVerifyStopReason.pendingAdd => '作成承認が必要です',
        CodingFlutterVerifyStopReason.notFlutter => 'Flutter 以外では検証しません',
        CodingFlutterVerifyStopReason.verifyOnlyFailed => '検証失敗',
        CodingFlutterVerifyStopReason.launchFailed =>
          state.index?.kind == CodingWorkspaceKind.swiftXcode
              ? 'ビルドを起動できませんでした'
              : 'flutter を起動できませんでした',
        CodingFlutterVerifyStopReason.timedOut => '検証がタイムアウトしました',
        CodingFlutterVerifyStopReason.packageInstall => 'パッケージ追加は人手で行ってください',
        CodingFlutterVerifyStopReason.setsExhausted =>
          '検証${state.harness.maxVerifySets}セットで打ち切り',
        CodingFlutterVerifyStopReason.noUpdateApplied => '修正を適用できませんでした',
        _ => '検証を止めました',
      },
      _ => '完了',
    };
  }

  /// 止まったときの「次にやること」。成功・次の手段が無い理由は空（12 V5）。
  String _verifyNextStepsText(
    CodingFlutterVerifyDecision decision,
    CodingFlutterVerifyResult? result,
  ) {
    if (decision.action == CodingFlutterVerifyAction.success) return '';
    return codingVerifyNextStepsText(
      reason: decision.reason,
      autoOn: state.localLlm.codingAutoApplyPatches,
      maxSets: state.harness.maxVerifySets,
      log: result?.log,
      command: result?.commandLabel,
    );
  }

  String _verifyNoticeText(
    CodingFlutterVerifyDecision decision,
    CodingFlutterVerifyResult? result,
  ) {
    if (decision.action == CodingFlutterVerifyAction.success) {
      if (state.index?.kind == CodingWorkspaceKind.swiftXcode) {
        final command = result?.commandLabel ?? 'ビルド';
        return '$command は成功しました。';
      }
      return 'flutter analyze と flutter test は成功しました。';
    }
    final autoOn = state.localLlm.codingAutoApplyPatches;
    final command = result?.commandLabel ?? '検証';
    final swift = state.index?.kind == CodingWorkspaceKind.swiftXcode;
    final detail = switch (decision.reason) {
      CodingFlutterVerifyStopReason.setsExhausted =>
        '自動検証の修正を${state.harness.maxVerifySets}セット行いましたが、$command はまだ失敗しています。ここで止めました。自動実行は ON のままです。',
      CodingFlutterVerifyStopReason.noUpdateApplied =>
        '自動修正でファイルを更新も作成もできなかったため、ここで止めました。自動実行は ON のままです。',
      CodingFlutterVerifyStopReason.pendingAdd =>
        '新規ファイルを自動作成できませんでした。カードの理由を確認し、必要なら「作成」を押してください。自動実行は ON のままです。',
      CodingFlutterVerifyStopReason.timedOut =>
        autoOn
            ? '$command が時間内に終わらなかったため、ここで止めました。自動実行は ON のままです。'
            : '$command が時間内に終わらなかったため、ここで止めました。自動実行が OFF のため自動修正はしません。',
      CodingFlutterVerifyStopReason.launchFailed =>
        autoOn
            ? '${swift ? 'ビルド' : 'flutter'} を起動できませんでした（${result?.launchError ?? '実行ファイルが見つからないか起動に失敗'}）。ここで止めました。自動実行は ON のままです。'
            : '${swift ? 'ビルド' : 'flutter'} を起動できませんでした（${result?.launchError ?? '実行ファイルが見つからないか起動に失敗'}）。自動実行が OFF のため自動修正はしません。',
      CodingFlutterVerifyStopReason.verifyOnlyFailed =>
        '$command は失敗しました。自動実行が OFF のため、修正の自動適用はしません。',
      CodingFlutterVerifyStopReason.notFlutter =>
        'このワークスペースは Flutter ではないため、flutter analyze と flutter test は実行しません。',
      CodingFlutterVerifyStopReason.packageInstall =>
        autoOn
            ? '新しいパッケージの追加が必要です。pubspec.yaml への記述とインストールは人が行ってください。ここで止めました。自動実行は ON のままです。'
            : '新しいパッケージの追加が必要です。pubspec.yaml への記述とインストールは人が行ってください。',
      CodingFlutterVerifyStopReason.none => '自動検証を止めました。',
    };
    final next = _verifyNextStepsText(decision, result);
    final head = next.isEmpty ? detail : '$detail\n\n$next';
    final log = result?.log.trim() ?? '';
    if (log.isEmpty ||
        decision.reason == CodingFlutterVerifyStopReason.pendingAdd ||
        decision.reason == CodingFlutterVerifyStopReason.notFlutter ||
        decision.reason == CodingFlutterVerifyStopReason.packageInstall) {
      return head;
    }
    final code = result?.exitCode;
    final codeLine = code == null ? '' : '\n終了コード: $code';
    return '$head$codeLine\n\n【ログ】\n$log';
  }

  Future<void> _onApplyPatch(
    CodingAssistApplyPatchRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch != null && patch.isAddFile) {
      await _approveCreateFileById(event.patchId, emit);
      return;
    }
    await _applyPatchById(event.patchId, emit, auto: false);
  }

  Future<void> _onApproveCreateFile(
    CodingAssistApproveCreateFileRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    await _approveCreateFileById(event.patchId, emit);
  }

  /// Add File をディスクへ作る。自動実行中は [auto] で件数に数える。
  Future<void> _approveCreateFileById(
    String patchId,
    Emitter<CodingAssistState> emit, {
    bool auto = false,
  }) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final patch = state.pendingPatches
        .where((p) => p.id == patchId)
        .firstOrNull;
    if (patch == null) return;
    if (patch.status == CodingPatchStatus.applied) return;
    if (!patch.isAddFile) {
      await _applyPatchById(patchId, emit, auto: false);
      return;
    }

    try {
      // 作成先はパッチの Add File パスのみ（左メニュー選択位置は使わない）。
      final rel = _normalizeWorkspacePath(patch.relativePath);
      if (rel.isEmpty) {
        if (auto) await _revealPatchForHuman(emit, patchId);
        emit(state.copyWith(errorMessage: '作成できません: パスが空です'));
        return;
      }
      if (CodingFlowFile.isFlowPath(rel)) {
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(
                    relativePath: rel,
                    errorMessage: CodingFlowFile.agentUnsupportedMessage,
                    omitCard: false,
                  )
                else
                  p,
            ],
            errorMessage:
                '作成できません: $rel\n${CodingFlowFile.agentUnsupportedMessage}',
            agentStatusMessage: 'フロー図は Agent 対象外: $rel',
          ),
        );
        return;
      }
      if (!rel.contains('/')) {
        final sample = CodingWorkspaceKindDetect.samplesFor(
          state.index?.kind ?? CodingWorkspaceKind.generic,
        ).addFile;
        final msg =
            '作成先はディレクトリを含む相対パスが必要です（例: $sample）。'
            'ファイル名だけの提案は作成できません。配置先を明示して再提案してください。';
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(
                    relativePath: rel,
                    errorMessage: msg,
                    omitCard: false,
                  )
                else
                  p,
            ],
            errorMessage: '作成できません: $rel\nディレクトリ付きパスで再提案が必要です',
            agentStatusMessage: '作成先不明: $rel',
          ),
        );
        return;
      }

      final content =
          CodingPatchApplier.addFileContent(patch) ??
          patch.newSnippet?.replaceAll('\r\n', '\n') ??
          '';

      final resolved = _resolveWorkspaceFile(rel);
      if (resolved == null) {
        emit(state.copyWith(errorMessage: '作成できません: $rel'));
        return;
      }
      final place = resolved.location;
      final wsPath = resolved.workspacePath;
      final file = File(place.absolute);
      final open = state.openTabs
          .where((t) => t.relativePath.replaceAll('\\', '/') == wsPath)
          .firstOrNull;

      final existing =
          open?.content ??
          (await file.exists() ? await CodingTextFile.read(file) : '');
      if (existing.trim().isNotEmpty) {
        final conflict = patch.copyWith(
          relativePath: rel,
          errorMessage: codingAddFileExistsMessage,
        );
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id) conflict else p,
            ],
            errorMessage: auto ? null : '作成できません: $rel\n既に存在するファイルです',
            clearError: auto,
            agentStatusMessage: auto ? '既存を確認して再提案: $rel' : '作成衝突: $rel',
          ),
        );
        if (auto) {
          await _startReproposeFromCurrent(
            emit,
            [conflict],
            kindsById: {conflict.id: _CodingReproposeKind.addExists},
          );
        }
        return;
      }

      await file.parent.create(recursive: true);
      await file.writeAsString(content);
      _rememberWrittenPath(wsPath);
      await _deleteUnsavedBackup(wsPath);
      var membershipNote = '';
      final anchorRoot = state.workspaceFolders.isEmpty
          ? state.workspaceRoot
          : state.workspaceFolders.first.rootPath;
      if (place.innerRelative.toLowerCase().endsWith('.swift') &&
          state.index?.kind == CodingWorkspaceKind.swiftXcode &&
          anchorRoot != null &&
          CodingWorkspaceSession.compareKey(place.rootPath) ==
              CodingWorkspaceSession.compareKey(anchorRoot)) {
        final note = await codingEnsureSwiftTargetMembership(
          workspaceRoot: place.rootPath,
          relativePath: place.innerRelative,
        );
        if (note != null && note.trim().isNotEmpty) {
          membershipNote = note.trim();
        }
      }

      final scanned = await _scanWorkspace(place.rootPath);
      final index = _ensureIndexedFile(scanned, place.innerRelative);
      final withIndex = _withFolderIndex(state, place.rootPath, index);

      var tabs = state.openTabs;
      if (open != null) {
        tabs = [
          for (final t in tabs)
            if (t.relativePath.replaceAll('\\', '/') == wsPath)
              t.copyWith(content: content, dirty: false)
            else
              t,
        ];
      } else {
        tabs = [...tabs, CodingOpenTab(relativePath: wsPath, content: content)];
      }

      final pending = _withPatchStatus(
        state.pendingPatches,
        patch.id,
        CodingPatchStatus.applied,
        relativePath: wsPath,
        omitCard: auto ? true : null,
      );
      final thread = state.thread?.copyWith(
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      if (thread != null) await _repository.saveThread(thread);
      if (auto) {
        _updatesAppliedThisCycle++;
        _updatesAppliedThisSet++;
      }

      emit(
        withIndex.copyWith(
          openTabs: tabs,
          activeTabPath: wsPath,
          pendingPatches: pending,
          thread: thread,
          bumpEditorBufferEpoch: true,
          agentStatusMessage: membershipNote.isEmpty
              ? (auto ? '自動作成: $wsPath' : '作成: $wsPath')
              : '${auto ? '自動作成' : '作成'}: $wsPath / $membershipNote',
          clearError: true,
        ),
      );
    } catch (e) {
      if (auto) await _revealPatchForHuman(emit, patchId);
      emit(state.copyWith(errorMessage: 'ファイル作成失敗: $e'));
    }
  }

  Future<void> _applyPatchById(
    String patchId,
    Emitter<CodingAssistState> emit, {
    required bool auto,
  }) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final patch = state.pendingPatches
        .where((p) => p.id == patchId)
        .firstOrNull;
    if (patch == null) return;
    if (patch.status == CodingPatchStatus.applied ||
        patch.status == CodingPatchStatus.staged) {
      return;
    }

    try {
      final rel = _normalizeWorkspacePath(patch.relativePath);
      if (rel.isEmpty) {
        if (auto) await _revealPatchForHuman(emit, patchId);
        emit(state.copyWith(errorMessage: '適用できません: パスが空です'));
        return;
      }
      if (CodingFlowFile.isFlowPath(rel)) {
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(
                    relativePath: rel,
                    errorMessage: CodingFlowFile.agentUnsupportedMessage,
                    omitCard: false,
                  )
                else
                  p,
            ],
            errorMessage:
                '適用できません: $rel\n${CodingFlowFile.agentUnsupportedMessage}',
            agentStatusMessage: 'フロー図は Agent 対象外: $rel',
          ),
        );
        return;
      }
      final workingPatch = rel == patch.relativePath
          ? patch
          : patch.copyWith(relativePath: rel);

      final file = _fileAt(rel);
      if (file == null) {
        emit(state.copyWith(errorMessage: 'パスを解決できません: $rel'));
        return;
      }
      final open = state.openTabs
          .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
          .firstOrNull;

      // 適用を試した本文。同じ Patch を同じ本文へ出し直したかの判定に使う。
      final triedBases = <String>[];
      String? appliedBase;
      CodingPatchApplyResult tryApply(String base) {
        triedBases.add(base);
        final detailed = CodingPatchApplier.applyDetailed(
          baseContent: base,
          patch: workingPatch,
        );
        CodingPatchApplyResult outcome = detailed;
        if (detailed.status != CodingPatchApplyStatus.applied && auto) {
          final ranged = CodingPatchApplier.applyReplaceRange(
            baseContent: base,
            patch: workingPatch,
            maxLines: state.harness.maxReplaceRangeLines,
          );
          if (ranged != null) {
            outcome = CodingPatchApplyResult.applied(ranged);
          } else {
            final inserted = CodingPatchApplier.applyInsertAtLine(
              baseContent: base,
              patch: workingPatch,
            );
            if (inserted != null) {
              outcome = CodingPatchApplyResult.applied(inserted);
            }
          }
        }
        if (outcome.status == CodingPatchApplyStatus.applied) {
          appliedBase = base;
        }
        return outcome;
      }

      CodingPatchApplyResult? best;
      String? bestBase;
      void consider(CodingPatchApplyResult r, String base) {
        if (best == null) {
          best = r;
          bestBase = base;
          return;
        }
        // applied を最優先、次に conflict、failed は最後
        if (r.status == CodingPatchApplyStatus.applied) {
          best = r;
          bestBase = base;
        } else if (r.status == CodingPatchApplyStatus.addExistsConflict &&
            best!.status == CodingPatchApplyStatus.failed) {
          best = r;
          bestBase = base;
        }
      }

      if (open != null) {
        consider(tryApply(open.content), open.content);
      }
      if (best?.status != CodingPatchApplyStatus.applied &&
          await file.exists()) {
        final disk = await CodingTextFile.read(file);
        if (open == null || disk != open.content) {
          consider(tryApply(disk), disk);
        }
      }
      if (best?.status != CodingPatchApplyStatus.applied &&
          open == null &&
          !await file.exists()) {
        consider(tryApply(''), '');
      }
      // タブもディスクも無い／空扱いで未試行なら空ベースを試す
      if (best == null) {
        final fallback = open?.content ?? '';
        consider(tryApply(fallback), fallback);
      }

      final outcome = best ?? const CodingPatchApplyResult.failed();
      // Undo 用は実際にマッチしたベース（appliedBase／bestBase）を正とする。
      final beforeForStage = appliedBase ?? bestBase;

      if (outcome.status == CodingPatchApplyStatus.addExistsConflict) {
        const msg = 'このパスは既に存在するため Add File を適用できません。Update で出し直します…';
        final prefix = auto ? '自動適用できません' : '適用できません';
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(relativePath: rel, errorMessage: msg)
                else
                  p,
            ],
            agentStatusMessage: 'Add 衝突→再提案: $rel',
            errorMessage: '$prefix: $rel\n既に存在するファイルです。Update File で再提案させます',
          ),
        );
        await _startReproposeFromCurrent(
          emit,
          [workingPatch],
          kindsById: {workingPatch.id: _CodingReproposeKind.addExists},
        );
        return;
      }

      final nextContent = outcome.content;
      if (outcome.status != CodingPatchApplyStatus.applied ||
          nextContent == null) {
        final insertOnly =
            workingPatch.isAddFile ||
            CodingPatchApplier.isInsertOnlyPatch(workingPatch);
        final kind = insertOnly
            ? _CodingReproposeKind.addOrEmpty
            : _CodingReproposeKind.generic;
        final prefix = auto ? '自動適用できません' : '適用できません';
        // すでに現状へ反映されている提案は、失敗にも再提案にもしない。
        if (!workingPatch.isAddFile &&
            triedBases.any(
              (b) => CodingPatchApplier.isAlreadyApplied(
                baseContent: b,
                patch: workingPatch,
              ),
            )) {
          await _markPatchesAlreadyApplied(emit, [
            workingPatch,
          ], hideCard: auto);
          return;
        }
        // 失敗の理由。再提案の指示とカードの案内に使う。
        final failure = CodingPatchApplier.diagnoseFailure(
          baseContent: triedBases.isEmpty ? '' : triedBases.first,
          patch: workingPatch,
        );
        if (failure != null) _reproposeFailures[patch.id] = failure;
        // 同じ Patch を同じ内容のファイルへ出し直しても、結果は同じ。
        // 再提案を重ねず、カードに理由を残して人へ返す。
        final failureKey = CodingFailureMemory.applyKey(
          path: rel,
          proposalBody: CodingFenceParser.proposalBody(workingPatch),
          baseContent: triedBases.join('\u0000'),
        );
        if (_failureMemory.applyFailedBefore(failureKey)) {
          const repeated =
              '同じ変更案が、同じ内容のファイルにもう一度出されました。'
              '適用できない結果は変わらないため、再提案を止めました。'
              '対象の関数を開いて取り込み、直したい箇所を指定して送り直してください。';
          emit(
            state.copyWith(
              pendingPatches: [
                for (final p in state.pendingPatches)
                  if (p.id == patch.id)
                    p.copyWith(
                      relativePath: rel,
                      errorMessage: repeated,
                      omitCard: false,
                    )
                  else
                    p,
              ],
              agentStatusMessage: '同じ変更案の適用失敗: $rel',
              generationTrace: _appendGenerationTrace(
                state.generationTrace,
                '（同じ変更案が同じ内容のファイルに再び出たため、再提案しません: $rel）',
              ),
              errorMessage: '$prefix: $rel\n同じ変更案が繰り返されたため、再提案を止めました',
            ),
          );
          return;
        }
        _failureMemory.noteApplyFailure(failureKey);
        final msg = failure == null
            ? 'ベースと一致しないため適用できません。現状を正として再提案します…'
            : '適用できません: ${failure.summary}。現状を正として再提案します…';
        emit(
          state.copyWith(
            pendingPatches: [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(relativePath: rel, errorMessage: msg)
                else
                  p,
            ],
            agentStatusMessage: '適用失敗→再提案: $rel',
            errorMessage: '$prefix: $rel\n現状ファイルを正として Agent に再提案させます',
          ),
        );
        await _startReproposeFromCurrent(
          emit,
          [workingPatch],
          kindsById: {workingPatch.id: kind},
        );
        return;
      }

      final beforeContent = beforeForStage ?? open?.content ?? '';
      final highlight = CodingPatchApplier.highlightRangeAfterApply(
        beforeContent: beforeContent,
        afterContent: nextContent,
      );

      await file.parent.create(recursive: true);
      await file.writeAsString(nextContent);
      _rememberWrittenPath(rel);
      await _deleteUnsavedBackup(rel);
      var tabs = state.openTabs;
      if (open != null) {
        tabs = [
          for (final t in tabs)
            if (t.relativePath.replaceAll('\\', '/') == rel)
              t.copyWith(content: nextContent, dirty: false)
            else
              t,
        ];
      } else {
        tabs = [
          ...tabs,
          CodingOpenTab(relativePath: rel, content: nextContent),
        ];
      }

      // 本文一致で入れたあとは staged（エディタで Keep／Undo）。
      // ディスクにも書いて検証ループは回せる。Undo で before に戻す。
      final pending = [
        for (final p in state.pendingPatches)
          if (p.id == patch.id)
            p.copyWith(
              status: CodingPatchStatus.staged,
              relativePath: rel,
              clearError: true,
              omitCard: auto ? true : null,
              stagedBeforeContent: beforeContent,
              stagedAfterContent: nextContent,
              stagedHighlightStart: highlight?.start,
              stagedHighlightEnd: highlight?.end,
            )
          else
            p,
      ];
      final thread = state.thread?.copyWith(
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      if (thread != null) await _repository.saveThread(thread);
      if (auto && !workingPatch.isAddFile) {
        _updatesAppliedThisCycle++;
        _updatesAppliedThisSet++;
      }
      emit(
        state.copyWith(
          openTabs: tabs,
          activeTabPath: rel,
          pendingPatches: pending,
          thread: thread,
          bumpEditorBufferEpoch: true,
          revealLine: highlight?.start,
          revealOffset: highlight == null ? null : 0,
          revealLength: highlight == null
              ? null
              : _revealLengthForLines(
                  nextContent,
                  highlight.start,
                  highlight.end,
                ),
          agentStatusMessage: auto
              ? 'エディタに仮適用（Keep／Undo）: $rel'
              : 'エディタに仮適用: $rel',
        ),
      );
    } catch (e) {
      if (auto) await _revealPatchForHuman(emit, patchId);
      emit(state.copyWith(errorMessage: '${auto ? '自動適用' : '適用'}失敗: $e'));
    }
  }

  /// 仮適用後の変更行を選択するための文字数（先頭行 offset 0 から終了行末まで）。
  static int _revealLengthForLines(String content, int start1, int end1) {
    final lines = content.replaceAll('\r\n', '\n').split('\n');
    if (lines.isEmpty || start1 < 1) return 0;
    final start = start1.clamp(1, lines.length) - 1;
    final end = end1.clamp(start + 1, lines.length) - 1;
    var len = 0;
    for (var i = start; i <= end; i++) {
      len += lines[i].length;
      if (i < end) len += 1; // 改行
    }
    return len;
  }

  Future<void> _onRejectPatch(
    CodingAssistRejectPatchRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch != null && patch.isStaged) {
      await _restoreStagedPatch(patch, emit, remove: true);
      return;
    }
    final pending = [
      for (final p in state.pendingPatches)
        if (p.id != event.patchId) p,
    ];
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    emit(state.copyWith(pendingPatches: pending, thread: thread));
  }

  Future<void> _onMarkPatchApplied(
    CodingAssistMarkPatchAppliedRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final pending = _withPatchStatus(
      state.pendingPatches,
      event.patchId,
      CodingPatchStatus.applied,
      clearStaged: true,
    );
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    emit(state.copyWith(pendingPatches: pending, thread: thread));
  }

  Future<void> _onKeepStagedPatch(
    CodingAssistKeepStagedPatchRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch == null || !patch.isStaged) return;
    final pending = _withPatchStatus(
      state.pendingPatches,
      patch.id,
      CodingPatchStatus.applied,
      clearStaged: true,
    );
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    emit(
      state.copyWith(
        pendingPatches: pending,
        thread: thread,
        agentStatusMessage: 'Keep: ${patch.relativePath}',
        clearError: true,
      ),
    );
  }

  Future<void> _onUndoStagedPatch(
    CodingAssistUndoStagedPatchRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final patch = state.pendingPatches
        .where((p) => p.id == event.patchId)
        .firstOrNull;
    if (patch == null || !patch.isStaged) return;
    await _restoreStagedPatch(patch, emit, remove: false);
  }

  /// staged のうち1つの変更塊（hunk）だけ Keep／Undo する。
  /// Keep: Undo 基準（stagedBefore）へ取り込む。Undo: その塊だけ元に戻してディスクへ書く。
  Future<void> _onResolveStagedHunk(
    String patchId,
    int hunkIndex, {
    required bool keep,
    required Emitter<CodingAssistState> emit,
  }) async {
    final patch = state.pendingPatches
        .where((p) => p.id == patchId)
        .firstOrNull;
    if (patch == null || !patch.isStaged) return;
    final before = patch.stagedBeforeContent;
    final after = patch.stagedAfterContent;
    if (before == null || after == null) return;
    final resolved = CodingInlineDiff.resolveHunk(
      beforeContent: before,
      afterContent: after,
      hunkIndex: hunkIndex,
      keep: keep,
    );
    if (resolved == null) return;

    final root = state.workspaceRoot;
    final rel = _normalizeWorkspacePath(patch.relativePath);
    final contentChanged = resolved.afterContent != after;
    var tabs = state.openTabs;
    if (contentChanged) {
      if (root == null || rel.isEmpty) return;
      try {
        final file = _fileAt(rel);
        if (file == null) return;
        await file.parent.create(recursive: true);
        await file.writeAsString(resolved.afterContent);
        _rememberWrittenPath(rel);
        await _deleteUnsavedBackup(rel);
      } catch (e) {
        emit(state.copyWith(errorMessage: 'Undo 失敗: $e'));
        return;
      }
      tabs = [
        for (final t in tabs)
          if (t.relativePath.replaceAll('\\', '/') == rel)
            t.copyWith(content: resolved.afterContent, dirty: false)
          else
            t,
      ];
    }

    final kept = patch.stagedKeptHunks + (keep ? 1 : 0);
    final done = resolved.remainingHunks <= 0;
    final List<CodingProposedPatch> pending;
    if (done) {
      // 全 hunk 解決。1つでも Keep していれば適用済み、全部 Undo なら pending に戻す。
      final status = kept > 0
          ? CodingPatchStatus.applied
          : CodingPatchStatus.pending;
      pending = _withPatchStatus(
        state.pendingPatches,
        patch.id,
        status,
        clearStaged: true,
      );
    } else {
      final highlight = CodingPatchApplier.highlightRangeAfterApply(
        beforeContent: resolved.beforeContent,
        afterContent: resolved.afterContent,
      );
      pending = [
        for (final x in state.pendingPatches)
          if (x.id == patch.id)
            x.copyWith(
              stagedBeforeContent: resolved.beforeContent,
              stagedAfterContent: resolved.afterContent,
              stagedKeptHunks: kept,
              stagedHighlightStart: highlight?.start,
              stagedHighlightEnd: highlight?.end,
              clearStagedHighlight: highlight == null,
              clearError: true,
            )
          else
            x,
      ];
    }
    final thread = state.thread?.copyWith(
      pendingPatches: pending,
      updatedAt: DateTime.now(),
    );
    if (thread != null) await _repository.saveThread(thread);
    final remaining = resolved.remainingHunks <= 0
        ? 0
        : resolved.remainingHunks;
    emit(
      state.copyWith(
        openTabs: tabs,
        pendingPatches: pending,
        thread: thread,
        bumpEditorBufferEpoch: contentChanged,
        agentStatusMessage: done
            ? '${keep ? 'Keep' : 'Undo'}（全変更を確定）: ${patch.relativePath}'
            : '${keep ? 'Keep' : 'Undo'}（残り $remaining 箇所）: ${patch.relativePath}',
        clearError: true,
      ),
    );
  }

  /// staged を適用前本文へ戻す。[remove] ならカード除去、さもなくば pending に戻す。
  Future<void> _restoreStagedPatch(
    CodingProposedPatch patch,
    Emitter<CodingAssistState> emit, {
    required bool remove,
  }) async {
    final root = state.workspaceRoot;
    final rel = _normalizeWorkspacePath(patch.relativePath);
    final before = patch.stagedBeforeContent;
    if (root == null || rel.isEmpty || before == null) {
      // 復元不能ならカードだけ片付ける
      final pending = remove
          ? [
              for (final p in state.pendingPatches)
                if (p.id != patch.id) p,
            ]
          : _withPatchStatus(
              state.pendingPatches,
              patch.id,
              // hunk 単位で Keep 済みなら、残りを戻しても適用済み扱い
              patch.stagedKeptHunks > 0
                  ? CodingPatchStatus.applied
                  : CodingPatchStatus.pending,
              clearStaged: true,
            );
      final thread = state.thread?.copyWith(
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      if (thread != null) await _repository.saveThread(thread);
      emit(
        state.copyWith(
          pendingPatches: pending,
          thread: thread,
          agentStatusMessage: remove ? '却下: $rel' : 'Undo（本文なし）: $rel',
        ),
      );
      return;
    }

    try {
      final file = _fileAt(rel);
      if (file == null) {
        emit(state.copyWith(errorMessage: 'パスを解決できません: $rel'));
        return;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(before);
      _rememberWrittenPath(rel);
      await _deleteUnsavedBackup(rel);

      var tabs = state.openTabs;
      final open = tabs
          .where((t) => t.relativePath.replaceAll('\\', '/') == rel)
          .firstOrNull;
      if (open != null) {
        tabs = [
          for (final t in tabs)
            if (t.relativePath.replaceAll('\\', '/') == rel)
              t.copyWith(content: before, dirty: false)
            else
              t,
        ];
      }

      final pending = remove
          ? [
              for (final p in state.pendingPatches)
                if (p.id != patch.id) p,
            ]
          : [
              for (final p in state.pendingPatches)
                if (p.id == patch.id)
                  p.copyWith(
                    status: patch.stagedKeptHunks > 0
                        ? CodingPatchStatus.applied
                        : CodingPatchStatus.pending,
                    clearError: true,
                    clearStaged: true,
                  )
                else
                  p,
            ];
      final thread = state.thread?.copyWith(
        pendingPatches: pending,
        updatedAt: DateTime.now(),
      );
      if (thread != null) await _repository.saveThread(thread);
      emit(
        state.copyWith(
          openTabs: tabs,
          activeTabPath: rel,
          pendingPatches: pending,
          thread: thread,
          bumpEditorBufferEpoch: true,
          agentStatusMessage: remove ? '却下（Undo）: $rel' : 'Undo: $rel',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Undo 失敗: $e'));
    }
  }

  /// 指定パッチの status を更新（カードはリストに残す）。
  static List<CodingProposedPatch> _withPatchStatus(
    List<CodingProposedPatch> patches,
    String patchId,
    CodingPatchStatus status, {
    String? relativePath,
    bool clearStaged = false,
    bool? omitCard,
  }) {
    return [
      for (final p in patches)
        if (p.id == patchId)
          p.copyWith(
            status: status,
            relativePath: relativePath,
            clearError: true,
            clearStaged: clearStaged,
            omitCard: omitCard,
          )
        else
          p,
    ];
  }

  Future<void> _onNewThread(
    CodingAssistNewThreadRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isLogInvestigateMode) {
      final thread = CodingThread(
        id: const Uuid().v4(),
        title: CodingThread.placeholderTitle,
        workspaceRootPath: _logInvestigateWorkspaceKey,
        messages: const [],
        updatedAt: DateTime.now(),
      );
      _parkedLogThread = thread;
      emit(
        state.copyWith(
          thread: thread,
          pendingPatches: const [],
          draft: '',
          bumpDraftEpoch: true,
          streamingText: '',
          isHistoryOpen: false,
          isEditingLastUser: false,
          clearAppliedPromptActions: true,
          clearError: true,
          usedTokens: 0,
          warningLevel: CodingContextWarningLevel.none,
        ),
      );
      return;
    }
    final root = state.workspaceRoot;
    if (root == null) return;
    _resetFlutterVerifyCycle();
    final thread = CodingThread(
      id: const Uuid().v4(),
      title: CodingThread.placeholderTitle,
      workspaceRootPath: root,
      messages: const [],
      updatedAt: DateTime.now(),
    );
    await _repository.saveThread(thread);
    final summaries = await _repository.listSummaries();
    final used = _estimateUsedTokens(
      messages: const [],
      draft: '',
      clearAttached: true,
      clearAttachedOpenFiles: true,
      clearAttachedFolderStructures: true,
    );
    emit(
      state.copyWith(
        thread: thread,
        pendingPatches: const [],
        screenDesignCards: const [],
        clearScreenDesignQuestion: true,
        draft: '',
        bumpDraftEpoch: true,
        streamingText: '',
        threadSummaries: summaries,
        isHistoryOpen: false,
        isEditingLastUser: false,
        clearAttachedSelection: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
        clearPendingImages: true,
        clearAppliedPromptActions: true,
        usedTokens: used,
        warningLevel: CodingContextWarningLevel.none,
        agentStatusMessage: '新しい会話',
      ),
    );
  }

  Future<void> _onHistoryOpen(
    CodingAssistHistoryOpenRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    try {
      final summaries = await _repository.listSummaries();
      emit(
        state.copyWith(
          isHistoryOpen: true,
          threadSummaries: summaries,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '履歴の読込に失敗: $e'));
    }
  }

  void _onHistoryClose(
    CodingAssistHistoryCloseRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(state.copyWith(isHistoryOpen: false));
  }

  Future<void> _onOpenThread(
    CodingAssistOpenThreadRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    try {
      final thread = await _repository.loadThread(event.threadId);
      if (thread == null) {
        emit(state.copyWith(errorMessage: '会話が見つかりません'));
        return;
      }
      final pending = thread.pendingPatches
          .where((p) => p.status != CodingPatchStatus.rejected)
          .toList();
      final used = _estimateUsedTokens(
        messages: thread.messages,
        draft: state.draft,
        thread: thread,
        clearAttached: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
      );
      var warn = _warningFor(used);
      if (thread.compactedSummary != null &&
          warn != CodingContextWarningLevel.block) {
        warn = CodingContextWarningLevel.compacted;
      }
      emit(
        state.copyWith(
          thread: thread,
          pendingPatches: pending,
          isHistoryOpen: false,
          isEditingLastUser: false,
          streamingText: '',
          clearAttachedSelection: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
          clearPendingImages: true,
          clearAppliedPromptActions: true,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage: '履歴を開きました',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '会話の読込に失敗: $e'));
    }
  }

  Future<void> _onDeleteThread(
    CodingAssistDeleteThreadRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    try {
      await _repository.deleteThread(event.threadId);
      final summaries = await _repository.listSummaries();
      final deletingCurrent = state.thread?.id == event.threadId;
      if (deletingCurrent) {
        final root = state.workspaceRoot;
        if (root == null) {
          emit(
            state.copyWith(
              threadSummaries: summaries,
              clearThread: true,
              pendingPatches: const [],
              screenDesignCards: const [],
              clearScreenDesignQuestion: true,
            ),
          );
          return;
        }
        final thread = CodingThread(
          id: const Uuid().v4(),
          title: CodingThread.placeholderTitle,
          workspaceRootPath: root,
          messages: const [],
          updatedAt: DateTime.now(),
        );
        await _repository.saveThread(thread);
        final nextSummaries = await _repository.listSummaries();
        emit(
          state.copyWith(
            thread: thread,
            pendingPatches: const [],
            screenDesignCards: const [],
            clearScreenDesignQuestion: true,
            draft: '',
            streamingText: '',
            threadSummaries: nextSummaries,
            clearAttachedSelection: true,
            clearAttachedOpenFiles: true,
            clearAttachedFolderStructures: true,
            clearAppliedPromptActions: true,
            agentStatusMessage: '会話を削除しました',
          ),
        );
        return;
      }
      emit(state.copyWith(threadSummaries: summaries));
    } catch (e) {
      emit(state.copyWith(errorMessage: '削除に失敗: $e'));
    }
  }

  void _onSelectionAttached(
    CodingAssistSelectionAttached event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(
      state.copyWith(
        attachedSelection: event.selection,
        usedTokens: _estimateUsedTokens(attachedSelection: event.selection),
      ),
    );
  }

  void _onSelectionCleared(
    CodingAssistSelectionCleared event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(
      state.copyWith(
        clearAttachedSelection: true,
        usedTokens: _estimateUsedTokens(clearAttached: true),
      ),
    );
  }

  List<CodingHistoryChip> _historyChipsFromState() {
    final selection = state.attachedSelection;
    return [
      for (final file in state.attachedOpenFiles)
        CodingHistoryChip(
          kind: CodingHistoryChipKind.file,
          label: file.relativePath,
          path: file.relativePath,
        ),
      if (selection != null)
        CodingHistoryChip(
          kind: CodingHistoryChipKind.selection,
          label: '選択範囲: ${selection.relativePath}',
          path: selection.relativePath,
        ),
      for (final folder in state.attachedFolderStructures)
        CodingHistoryChip(
          kind: CodingHistoryChipKind.folder,
          label: 'フォルダ構造: ${folder.chipLabel}',
          path: folder.relativePath,
        ),
      for (final path in state.pendingImagePaths)
        CodingHistoryChip(
          kind: CodingHistoryChipKind.image,
          label: p.basename(path),
          path: path,
        ),
    ];
  }

  void _onImagesAttached(
    CodingAssistImagesAttached event,
    Emitter<CodingAssistState> emit,
  ) {
    if (!state.canAttachImages) {
      emit(
        state.copyWith(
          errorMessage: state.localLlm.codingImageInputEnabled
              ? '画像入力の mmproj がサーバに載っていません。モデル追加画面でオンにしてください'
              : '画像入力はオフです。モデル追加画面で、このモデルの画像入力をオンにしてください',
        ),
      );
      return;
    }
    final next = List<String>.from(state.pendingImagePaths);
    final rejected = <String>[];
    for (final raw in event.paths) {
      final path = raw.trim();
      if (path.isEmpty || next.contains(path)) continue;
      if (!codingIsAttachableImagePath(path)) {
        rejected.add(p.basename(path));
        continue;
      }
      if (next.length >= codingMaxAttachedImages) {
        rejected.add(p.basename(path));
        continue;
      }
      next.add(path);
    }
    emit(
      state.copyWith(
        pendingImagePaths: next,
        errorMessage: rejected.isEmpty
            ? null
            : '画像は png / jpeg / webp / gif を $codingMaxAttachedImages枚までです',
        clearError: rejected.isEmpty,
      ),
    );
  }

  void _onImageRemoved(
    CodingAssistImageRemoved event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(
      state.copyWith(
        pendingImagePaths: [
          for (final path in state.pendingImagePaths)
            if (path != event.path) path,
        ],
      ),
    );
  }

  Future<void> _onFolderFilesAttachRequested(
    CodingAssistFolderFilesAttachRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    final index = state.index;
    if (root == null || index == null) return;
    final paths = CodingFileTreeNode.filesUnderDirectory(
      _qualifiedRelativeFiles(),
      event.relativePath,
    );
    if (paths.isEmpty) {
      emit(state.copyWith(agentStatusMessage: 'このフォルダに付与できるファイルはありません'));
      return;
    }
    final openByPath = <String, String>{
      for (final tab in state.openTabs)
        tab.relativePath.replaceAll('\\', '/'): tab.content,
    };
    final files = <CodingAttachedOpenFile>[];
    var failed = 0;
    for (final rel in paths) {
      final fromTab = openByPath[rel];
      if (fromTab != null) {
        files.add(CodingAttachedOpenFile(relativePath: rel, content: fromTab));
        continue;
      }
      try {
        final file = _fileAt(rel);
        if (file == null || !await file.exists()) {
          failed++;
          continue;
        }
        files.add(
          CodingAttachedOpenFile(
            relativePath: rel,
            content: await CodingTextFile.read(file),
          ),
        );
      } catch (_) {
        failed++;
      }
    }
    if (files.isEmpty) {
      emit(state.copyWith(agentStatusMessage: 'ファイルを読めませんでした'));
      return;
    }
    _onOpenFilesAttached(CodingAssistOpenFilesAttached(files), emit);
    if (emit.isDone) return;
    final status = failed > 0
        ? 'フォルダのファイルを ${files.length} 件付与しました（$failed 件は読めませんでした）'
        : 'フォルダのファイルを ${files.length} 件付与しました';
    emit(state.copyWith(agentStatusMessage: status, clearError: true));
  }

  void _onFolderStructureAttached(
    CodingAssistFolderStructureAttached event,
    Emitter<CodingAssistState> emit,
  ) {
    final item = event.structure;
    if (item.block.trim().isEmpty) return;
    final path = item.relativePath.replaceAll('\\', '/');
    final next = [
      for (final current in state.attachedFolderStructures)
        if (current.relativePath != path) current,
      CodingAttachedFolderStructure(relativePath: path, block: item.block),
    ];
    emit(
      state.copyWith(
        attachedFolderStructures: next,
        usedTokens: _estimateUsedTokens(attachedFolderStructures: next),
        agentStatusMessage: 'フォルダ構造を付与しました',
      ),
    );
  }

  void _onFolderStructureRemoved(
    CodingAssistFolderStructureRemoved event,
    Emitter<CodingAssistState> emit,
  ) {
    final path = event.relativePath.replaceAll('\\', '/');
    final next = [
      for (final current in state.attachedFolderStructures)
        if (current.relativePath != path) current,
    ];
    emit(
      state.copyWith(
        attachedFolderStructures: next,
        usedTokens: _estimateUsedTokens(attachedFolderStructures: next),
      ),
    );
  }

  void _onOpenFilesAttached(
    CodingAssistOpenFilesAttached event,
    Emitter<CodingAssistState> emit,
  ) {
    if (event.files.isEmpty) return;
    final byPath = <String, CodingAttachedOpenFile>{
      for (final f in state.attachedOpenFiles)
        f.relativePath.replaceAll('\\', '/'): f,
    };
    for (final f in event.files) {
      final rel = f.relativePath.replaceAll('\\', '/');
      if (CodingFlowFile.isFlowPath(rel)) continue;
      // 截断は toPromptBlock 側。保持は全文（上限内）またはあらかじめ截断済み。
      byPath[rel] = CodingAttachedOpenFile(
        relativePath: rel,
        content: f.content.length > state.harness.openFileMaxChars
            ? f.content.substring(0, state.harness.openFileMaxChars)
            : f.content,
      );
    }
    final next = byPath.values.toList(growable: false);
    emit(
      state.copyWith(
        attachedOpenFiles: next,
        usedTokens: _estimateUsedTokens(attachedOpenFiles: next),
        agentStatusMessage: '取り込み中: ${next.length} 件',
        clearError: true,
      ),
    );
  }

  void _onOpenFileAttachmentRemoved(
    CodingAssistOpenFileAttachmentRemoved event,
    Emitter<CodingAssistState> emit,
  ) {
    final rel = event.relativePath.replaceAll('\\', '/');
    final next = [
      for (final f in state.attachedOpenFiles)
        if (f.relativePath.replaceAll('\\', '/') != rel) f,
    ];
    emit(
      state.copyWith(
        attachedOpenFiles: next,
        usedTokens: _estimateUsedTokens(attachedOpenFiles: next),
      ),
    );
  }

  void _onOpenFileAttachmentsCleared(
    CodingAssistOpenFileAttachmentsCleared event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(
      state.copyWith(
        clearAttachedOpenFiles: true,
        usedTokens: _estimateUsedTokens(clearAttachedOpenFiles: true),
      ),
    );
  }

  void _onEditLastUser(
    CodingAssistEditLastUserRequested event,
    Emitter<CodingAssistState> emit,
  ) {
    if (!state.canEditOrRevokeLastUser) return;
    final index = state.lastUserMessageIndex;
    final thread = state.thread;
    if (index == null || thread == null) return;
    final message = thread.messages[index];
    final view = codingUserHistoryView(message);
    final restored = view.split
        ? codingRestoreComposerAttachments(message.content, chips: view.chips)
        : null;
    final draft = view.split ? view.text : message.content;
    final files = restored?.files ?? const <CodingAttachedOpenFile>[];
    final folders =
        restored?.folders ?? const <CodingAttachedFolderStructure>[];
    emit(
      state.copyWith(
        draft: draft,
        bumpDraftEpoch: true,
        isEditingLastUser: true,
        attachedOpenFiles: view.split ? files : null,
        clearAttachedOpenFiles: !view.split,
        attachedFolderStructures: view.split ? folders : null,
        clearAttachedFolderStructures: !view.split,
        attachedSelection: restored?.selection,
        clearAttachedSelection: restored?.selection == null,
        appliedPromptActions: view.split ? message.fixedPrompts : null,
        clearAppliedPromptActions: !view.split,
        usedTokens: _estimateUsedTokens(
          draft: draft,
          attachedOpenFiles: view.split ? files : null,
          attachedFolderStructures: view.split ? folders : null,
          attachedSelection: restored?.selection,
          clearAttached: restored?.selection == null,
          clearAttachedOpenFiles: !view.split,
          clearAttachedFolderStructures: !view.split,
        ),
        agentStatusMessage: '直近のメッセージを編集中（送信で再生成）',
        clearError: true,
      ),
    );
  }

  Future<void> _onRerunLastUser(
    CodingAssistRerunLastUserRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (!state.canEditOrRevokeLastUser) return;
    final index = state.lastUserMessageIndex;
    final thread = state.thread;
    if (index == null || thread == null) return;
    final message = thread.messages[index];
    final content = message.content.trim();
    if (content.isEmpty) return;
    if (message.fixedPrompts.contains(CodingPromptAction.wireframeUi)) {
      await _rerunWireframe(message, emit);
      return;
    }
    final fixedPrompts = message.fixedPrompts;
    _resetFlutterVerifyCycle();
    _armFlutterVerifyIfMarked(content);
    _armDocumentOnlyTurn(actions: fixedPrompts, text: content);

    emit(
      state.copyWith(
        draft: '',
        bumpDraftEpoch: true,
        isEditingLastUser: true,
        clearAttachedSelection: true,
        clearAttachedOpenFiles: true,
        clearAttachedFolderStructures: true,
        usedTokens: _estimateUsedTokens(
          draft: '',
          clearAttached: true,
          clearAttachedOpenFiles: true,
          clearAttachedFolderStructures: true,
        ),
        agentStatusMessage: '直近のメッセージを再実行中…',
        clearError: true,
      ),
    );
    _reproposedCounts.clear();
    _precheckRetriedPaths.clear();
    _queuedRepropose.clear();
    await _runAgentTurn(
      emit,
      userText: content,
      clearDraft: true,
      honorEditLastUser: true,
      fixedPrompts: fixedPrompts,
      requestText: message.requestText ?? '',
      historyChips: codingUserHistoryView(message).chips,
    );
  }

  Future<void> _onRevokeLastTurn(
    CodingAssistRevokeLastTurnRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (!state.canEditOrRevokeLastUser) return;
    final thread = state.thread;
    final index = state.lastUserMessageIndex;
    if (thread == null || index == null) return;

    final trimmed = thread.copyWith(
      messages: thread.messages.sublist(0, index),
      pendingPatches: const [],
      updatedAt: DateTime.now(),
    );
    final draft = state.isEditingLastUser ? '' : state.draft;
    try {
      await _repository.saveThread(trimmed);
      final summaries = await _repository.listSummaries();
      emit(
        state.copyWith(
          thread: trimmed,
          pendingPatches: const [],
          screenDesignCards: const [],
          clearScreenDesignQuestion: true,
          draft: draft,
          bumpDraftEpoch: state.isEditingLastUser,
          isEditingLastUser: false,
          streamingText: '',
          threadSummaries: summaries,
          usedTokens: _estimateUsedTokens(
            messages: trimmed.messages,
            draft: draft,
          ),
          agentStatusMessage: 'とりけししました',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'とりけしの保存に失敗: $e'));
    }
  }

  Future<void> _onCodingModelChanged(
    CodingAssistCodingModelChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.codingBackend == CodingLlmBackend.strata) {
      return;
    }
    var busy = false;
    try {
      final settings = await _getConnectionSettings();
      final previous = settings.localLlm;
      final m = event.customModel;
      // ドロップダウンの再通知で同じモデルを切り直すと、送信不可のまま残る。
      if (previous.usesCustomCodingModel &&
          previous.codingCustomModelId == m.id &&
          previous.codingCustomGgufFileName == m.ggufFileName) {
        return;
      }
      final llm = previous.withCustomCodingModel(
        id: m.id,
        label: m.label,
        ggufFileName: m.ggufFileName,
        imageInputEnabled: m.imageInputEnabled,
        mmprojFileName: m.mmprojFileName,
      );
      await _saveConnectionSettings(settings.copyWith(localLlm: llm));
      if (emit.isDone) return;
      if (!_sidecarSession.wantRunning) {
        final used = _estimateUsedTokens(contextSize: llm.codingContextSize);
        var warn = _warningFor(used, contextSize: llm.codingContextSize);
        if (state.thread?.compactedSummary != null &&
            warn != CodingContextWarningLevel.block) {
          warn = CodingContextWarningLevel.compacted;
        }
        emit(
          state.copyWith(
            localLlm: llm,
            usedTokens: used,
            warningLevel: warn,
            agentStatusMessage: 'モデル設定を保存（停止中のためサーバ未反映）',
          ),
        );
        return;
      }
      emit(state.copyWith(isLlmBusy: true, agentStatusMessage: 'モデル切替中…'));
      busy = true;
      final launched = await _localLlmServerLauncher.applySettings(
        settings: llm.forServer(),
        previous: previous.forServer(),
        isHealthy: _localLlmClient.isReachable,
      );
      if (emit.isDone) return;
      _sidecarSession.isReady = true;
      final used = _estimateUsedTokens(contextSize: llm.codingContextSize);
      var warn = _warningFor(used, contextSize: llm.codingContextSize);
      if (state.thread?.compactedSummary != null &&
          warn != CodingContextWarningLevel.block) {
        warn = CodingContextWarningLevel.compacted;
      }
      emit(
        state.copyWith(
          localLlm: llm,
          isLlmBusy: false,
          sidecarReady: true,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage: _launchStatus(llm, launched),
          mtpDraftFileName: launched.mtpDraftFileName,
          clearMtpDraft: launched.mtpDraftFileName == null,
          loadedMmprojFileName: launched.mmprojFileName,
          clearLoadedMmproj: launched.mmprojFileName == null,
        ),
      );
      busy = false;
    } catch (e) {
      if (!emit.isDone) {
        emit(state.copyWith(isLlmBusy: false, errorMessage: 'モデル変更失敗: $e'));
      }
      busy = false;
    } finally {
      if (busy && !emit.isDone) {
        emit(state.copyWith(isLlmBusy: false));
      }
    }
  }

  Future<void> _onCodingThinkingChanged(
    CodingAssistCodingThinkingChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.codingBackend == CodingLlmBackend.strata) return;
    if (state.isGenerating || state.isLlmBusy) return;
    try {
      final settings = await _getConnectionSettings();
      final previous = settings.localLlm;
      if (previous.codingThinkingEnabled == event.enabled) return;
      final llm = previous.copyWith(codingThinkingEnabled: event.enabled);
      await _saveConnectionSettings(settings.copyWith(localLlm: llm));
      if (!_sidecarSession.wantRunning) {
        emit(
          state.copyWith(
            localLlm: llm,
            agentStatusMessage: event.enabled
                ? '思考モード: ON（停止中のためサーバ未反映）'
                : '思考モード: OFF（停止中のためサーバ未反映）',
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          isLlmBusy: true,
          agentStatusMessage: event.enabled ? '思考モードを ON…' : '思考モードを OFF…',
        ),
      );
      // previous を渡さないと forceRestart にならず、起動済みサーバへ接続するだけで終わる。
      final launched = await _localLlmServerLauncher.applySettings(
        settings: llm.forServer(),
        previous: previous.forServer(),
        isHealthy: _localLlmClient.isReachable,
        onStatus: (message) {
          if (!emit.isDone) {
            emit(state.copyWith(isLlmBusy: true, agentStatusMessage: message));
          }
        },
      );
      _sidecarSession.isReady = true;
      emit(
        state.copyWith(
          localLlm: llm,
          isLlmBusy: false,
          sidecarReady: true,
          agentStatusMessage: event.enabled ? '思考モード: ON' : '思考モード: OFF',
          mtpDraftFileName: launched.mtpDraftFileName,
          clearMtpDraft: launched.mtpDraftFileName == null,
          loadedMmprojFileName: launched.mmprojFileName,
          clearLoadedMmproj: launched.mmprojFileName == null,
        ),
      );
    } catch (e) {
      emit(state.copyWith(isLlmBusy: false, errorMessage: '思考モード変更失敗: $e'));
    }
  }

  /// Strata の思考段階。設定のみ更新し、サーバ再起動はしない。
  Future<void> _onStrataThinkingEffortChanged(
    CodingAssistStrataThinkingEffortChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.codingBackend != CodingLlmBackend.strata) return;
    if (state.isGenerating || state.isLlmBusy) return;
    try {
      final settings = await _getConnectionSettings();
      if (settings.strata.thinkingEffort == event.effort) return;
      final strata = settings.strata.copyWith(thinkingEffort: event.effort);
      await _saveConnectionSettings(settings.copyWith(strata: strata));
      emit(
        state.copyWith(
          strata: strata,
          agentStatusMessage: 'Strata 思考: ${event.effort.label}',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Strata 思考段階の変更に失敗: $e'));
    }
  }

  /// Agent自動実行。設定キーだけ更新し、llama-server は再起動しない。
  Future<void> _onAgentAutoRunChanged(
    CodingAssistAgentAutoRunChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    try {
      final settings = await _getConnectionSettings();
      final previous = settings.localLlm;
      if (previous.codingAutoApplyPatches == event.enabled) return;
      final llm = previous.copyWith(codingAutoApplyPatches: event.enabled);
      await _saveConnectionSettings(settings.copyWith(localLlm: llm));
      emit(
        state.copyWith(
          localLlm: llm,
          agentStatusMessage: event.enabled
              ? 'Agent自動実行: ON'
              : 'Agent自動実行: OFF',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Agent自動実行の変更失敗: $e'));
    }
  }

  /// 自動実行中の read_file 許可。設定キーだけ更新し、llama-server は再起動しない。
  Future<void> _onAgentAutoAllowReadFileChanged(
    CodingAssistAgentAutoAllowReadFileChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    try {
      final settings = await _getConnectionSettings();
      final previous = settings.localLlm;
      if (previous.codingAutoAllowReadFile == event.enabled) return;
      final llm = previous.copyWith(codingAutoAllowReadFile: event.enabled);
      await _saveConnectionSettings(settings.copyWith(localLlm: llm));
      emit(
        state.copyWith(
          localLlm: llm,
          agentStatusMessage: event.enabled
              ? '自動実行中の read_file: 許可'
              : '自動実行中の read_file: 禁止（アプリが本文を渡す）',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'read_file 許可の変更失敗: $e'));
    }
  }

  Future<void> _onWebLibraryDocsChanged(
    CodingAssistWebLibraryDocsChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    if (state.webLibraryDocsEnabled == event.enabled) return;
    try {
      await _uiSettingsLocalDataSource.saveWebLibraryDocsEnabled(event.enabled);
      var applied = state.appliedPromptActions;
      if (!event.enabled &&
          applied.contains(CodingPromptAction.fetchLatestDocs)) {
        applied = [
          for (final action in applied)
            if (action != CodingPromptAction.fetchLatestDocs) action,
        ];
      }
      emit(
        state.copyWith(
          webLibraryDocsEnabled: event.enabled,
          appliedPromptActions: applied,
          clearAppliedPromptActions: applied.isEmpty,
          agentStatusMessage: event.enabled
              ? '版付きライブラリ docs: ON（外部パッケージは Web の docs を先に参照）'
              : '版付きライブラリ docs: OFF',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'ライブラリ docs 設定の保存失敗: $e'));
    }
  }

  Future<void> _onWebCommunitySearchChanged(
    CodingAssistWebCommunitySearchChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    if (state.webCommunitySearchEnabled == event.enabled) return;
    try {
      await _uiSettingsLocalDataSource.saveWebCommunitySearchEnabled(
        event.enabled,
      );
      emit(
        state.copyWith(
          webCommunitySearchEnabled: event.enabled,
          agentStatusMessage: event.enabled
              ? 'コミュニティ検索: ON（許可リスト・パターン天井内）'
              : 'コミュニティ検索: OFF',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'コミュニティ検索設定の保存失敗: $e'));
    }
  }

  Future<void> _onWebUrlFetchChanged(
    CodingAssistWebUrlFetchChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    if (state.webUrlFetchEnabled == event.enabled) return;
    try {
      await _uiSettingsLocalDataSource.saveWebUrlFetchEnabled(event.enabled);
      var applied = state.appliedPromptActions;
      if (!event.enabled &&
          applied.contains(CodingPromptAction.fetchUrlInvestigate)) {
        applied = [
          for (final action in applied)
            if (action != CodingPromptAction.fetchUrlInvestigate) action,
        ];
      }
      emit(
        state.copyWith(
          webUrlFetchEnabled: event.enabled,
          appliedPromptActions: applied,
          clearAppliedPromptActions: applied.isEmpty,
          agentStatusMessage: event.enabled
              ? 'URL からページを取得: ON'
              : 'URL からページを取得: OFF',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'URL 取得設定の保存失敗: $e'));
    }
  }

  Future<void> _onOutboundErrorLogsChanged(
    CodingAssistOutboundErrorLogsChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating || state.isLlmBusy) return;
    if (state.outboundErrorLogsEnabled == event.enabled) return;
    try {
      await _uiSettingsLocalDataSource.saveOutboundErrorLogsEnabled(
        event.enabled,
      );
      emit(
        state.copyWith(
          outboundErrorLogsEnabled: event.enabled,
          agentStatusMessage: event.enabled
              ? 'エラーログ外向き: ON（正規化後のみ）'
              : 'エラーログ外向き: OFF（ローカルのみ）',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '送信範囲設定の保存失敗: $e'));
    }
  }

  /// 現在のパターンとユーザー設定から参照能力を決める。
  CodingRetrieveCapabilities _retrieveCapabilities({
    bool forceDocs = false,
    bool forceFetchUrl = false,
    bool failContext = false,
  }) {
    final system = CodingPatternProfiles.systemFor(state.index?.kind);
    final level = state.patternSelection.levelOf(system);
    final profile = CodingPatternProfiles.of(system, level);
    return CodingRetrieveCapabilities.resolve(
      webMode: profile.webMode,
      ragDepth: profile.ragDepth,
      userDocsEnabled: state.webLibraryDocsEnabled,
      userCommunityEnabled: state.webCommunitySearchEnabled,
      userUrlFetchEnabled: state.webUrlFetchEnabled,
      allowOutboundErrorLogs: state.outboundErrorLogsEnabled,
      forceDocs: forceDocs,
      forceFetchUrl: forceFetchUrl,
      failContext: failContext,
    );
  }

  Future<void> _onCompactContext(
    CodingAssistCompactContextRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating) return;
    final thread = state.thread;
    if (thread == null || thread.messages.isEmpty) {
      emit(state.copyWith(agentStatusMessage: '圧縮する会話がありません'));
      return;
    }
    final compacted = _compactThread(thread);
    if (compacted == null) {
      emit(state.copyWith(agentStatusMessage: 'これ以上圧縮できません（直近ターンは維持）'));
      return;
    }
    final used = _estimateUsedTokens(thread: compacted, draft: state.draft);
    var warn = _warningFor(used);
    if (warn != CodingContextWarningLevel.block) {
      warn = CodingContextWarningLevel.compacted;
    }
    final saved = compacted.copyWith(contextWarningLevel: warn);
    try {
      await _repository.saveThread(saved);
      emit(
        state.copyWith(
          thread: saved,
          usedTokens: used,
          warningLevel: warn,
          agentStatusMessage: 'コンテキストを圧縮しました',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '圧縮の保存に失敗: $e'));
    }
  }

  void _onErrorConsumed(
    CodingAssistErrorConsumed event,
    Emitter<CodingAssistState> emit,
  ) {
    emit(state.copyWith(clearError: true));
  }

  Future<void> _onGenerateAgentMap(
    CodingAssistGenerateAgentMapRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final withLlm = event.mode == CodingAgentMapGenerateMode.withLlm;
    if (withLlm) {
      if (state.isGenerating || state.isLlmBusy) {
        emit(
          state.copyWith(
            errorMessage: 'Agent 実行中は LLM 実装マップを開始できません',
            clearWorkspaceStatus: true,
          ),
        );
        return;
      }
      if (!state.sidecarReady) {
        emit(
          state.copyWith(
            errorMessage: 'ローカル LLM が未起動です。フッターから起動してください',
            clearWorkspaceStatus: true,
          ),
        );
        return;
      }
      final chat = state.agentChatSettings(
        strataModelId: _strataServerLauncher.resolvedModelId,
      );
      if (!chat.hasEndpoint) {
        emit(
          state.copyWith(
            errorMessage: 'コーディング用 LLM の接続先が未設定です',
            clearWorkspaceStatus: true,
          ),
        );
        return;
      }
    }

    emit(
      state.copyWith(
        workspaceStatusMessage: withLlm ? '実装マップを生成中（骨格）…' : '実装マップを生成中…',
        isLlmBusy: withLlm ? true : null,
        clearError: true,
      ),
    );
    try {
      var index = state.index;
      if (index == null || index.rootPath != root) {
        index = await _scanWorkspace(root);
      }
      var built = CodingAgentMapBuilder.build(index);
      await CodingAgentMapWriter.write(root, built);

      if (withLlm) {
        final chat = state.agentChatSettings(
          strataModelId: _strataServerLauncher.resolvedModelId,
        );
        final modules = <CodingAgentMapModule>[];
        final total = built.modules.length;
        var enrichedCount = 0;
        for (var i = 0; i < built.modules.length; i++) {
          final module = built.modules[i];
          emit(
            state.copyWith(
              workspaceStatusMessage:
                  '実装マップ LLM（${i + 1}/$total） ${module.id}…',
              isLlmBusy: true,
            ),
          );
          try {
            final excerpts = await CodingAgentMapEnricher.loadExcerpts(
              root,
              module.files,
            );
            final prompt = CodingAgentMapEnricher.userPrompt(
              kind: built.wsKind,
              module: module,
              fileExcerpts: excerpts,
            );
            final reply = await _localLlmClient.chat(
              settings: chat,
              prompt: prompt,
              systemPrompt: CodingAgentMapEnricher.systemPrompt,
              maxTokens: 1024,
            );
            final parsed = CodingAgentMapEnricher.parseReply(reply);
            if (parsed == null) {
              modules.add(module);
            } else {
              modules.add(CodingAgentMapEnricher.apply(module, parsed));
              enrichedCount++;
            }
          } catch (_) {
            // 1 module 失敗でも残りを続ける。骨格のまま残す。
            modules.add(module);
          }
        }
        built = built.withModules(modules, llmEnriched: enrichedCount > 0);
        await CodingAgentMapWriter.write(root, built);
      }

      final scanned = await _scanWorkspace(root);
      final label = withLlm
          ? '実装マップ更新（LLM ${built.modules.length} modules）'
          : '実装マップ更新（${built.modules.length} modules）';
      emit(
        _withFolderIndex(state, root, scanned).copyWith(
          workspaceStatusMessage: label,
          isLlmBusy: false,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          errorMessage: '実装マップの生成に失敗: $e',
          isLlmBusy: false,
          clearWorkspaceStatus: true,
        ),
      );
    }
  }

  Future<void> _onRefreshWorkspace(
    CodingAssistRefreshWorkspaceRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    emit(state.copyWith(workspaceStatusMessage: '索引を更新中…', clearError: true));
    try {
      var folders = state.workspaceFolders;
      CodingWorkspaceIndex index;
      String? branch;
      if (folders.isEmpty) {
        index = await _scanWorkspace(root);
        branch = await CodingGit.currentBranch(root);
      } else {
        final refreshed = <CodingWorkspaceFolder>[];
        for (final folder in folders) {
          final scanned = await _scanWorkspace(folder.rootPath);
          final folderBranch = await CodingGit.currentBranch(folder.rootPath);
          refreshed.add(
            folder.copyWith(
              index: scanned,
              gitBranch: folderBranch,
              clearGitBranch: folderBranch == null,
            ),
          );
        }
        folders = refreshed;
        index = folders.first.index;
        branch = folders.first.gitBranch;
      }
      final nextTabs = <CodingOpenTab>[];
      for (final tab in state.openTabs) {
        final file = _fileAt(tab.relativePath);
        if (file == null || !await file.exists()) continue;
        if (tab.imagePreview || tab.dirty) {
          nextTabs.add(tab);
        } else {
          nextTabs.add(
            tab.copyWith(
              content: await CodingTextFile.read(file),
              dirty: false,
            ),
          );
        }
      }
      String? active = state.activeTabPath;
      if (active != null && !nextTabs.any((t) => t.relativePath == active)) {
        active = nextTabs.isEmpty ? null : nextTabs.last.relativePath;
      }
      emit(
        state.copyWith(
          workspaceFolders: folders,
          index: index,
          gitBranch: branch,
          clearGitBranch: branch == null,
          openTabs: nextTabs,
          activeTabPath: active,
          clearActiveTab: active == null,
          bumpEditorBufferEpoch: true,
          workspaceStatusMessage:
              '${index.rootLabel}（${index.relativeFiles.length} files）',
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(errorMessage: '更新失敗: $e', clearWorkspaceStatus: true),
      );
    }
  }

  /// VS Code 等で保存したあと、表示中タブだけディスクから取り直す（未保存は破棄）。
  Future<void> _onReloadActiveTabFromDisk(
    CodingAssistReloadActiveTabFromDiskRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final rel = state.activeTabPath?.replaceAll('\\', '/');
    if (rel == null) return;
    if (!codingIsExternalTabPath(rel) && state.workspaceRoot == null) return;
    try {
      final file = _fileAt(rel);
      if (file == null || !await file.exists()) {
        emit(state.copyWith(errorMessage: '再読込できません（ディスクにありません）: $rel'));
        return;
      }
      final tab = _tabByPath(rel);
      if (tab?.imagePreview == true) {
        emit(
          state.copyWith(
            workspaceStatusMessage: '再読込: $rel',
            clearError: true,
            bumpEditorBufferEpoch: true,
          ),
        );
        return;
      }
      final content = await CodingTextFile.read(file);
      await _deleteUnsavedBackup(rel);
      emit(
        state.copyWith(
          openTabs: [
            for (final t in state.openTabs)
              if (t.relativePath.replaceAll('\\', '/') == rel)
                t.copyWith(
                  content: content,
                  dirty: false,
                  reloadEpoch: t.reloadEpoch + 1,
                )
              else
                t,
          ],
          workspaceStatusMessage: '再読込: $rel',
          clearError: true,
          bumpEditorBufferEpoch: true,
        ),
      );
      _syncUnsavedBackupTimer();
    } catch (e) {
      emit(state.copyWith(errorMessage: '再読込失敗: $e'));
    }
  }

  Future<void> _onCreateUntitledFile(
    CodingAssistCreateUntitledFileRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final parent = _normalizeRelDir(event.parentRelativeDir);
    final used = <String>[
      ...?state.index?.relativeFiles,
      ...?state.index?.relativeDirectories,
      for (final tab in state.openTabs) tab.relativePath,
    ];
    for (var attempt = 0; attempt < 1000; attempt++) {
      final name = codingAssistNextUntitledName(
        relativePaths: used,
        parentRelativeDir: parent,
      );
      final rel = parent.isEmpty ? name : '$parent/$name';
      final resolved = _resolveWorkspaceFile(rel);
      final abs = resolved?.location.absolute;
      if (abs == null) {
        used.add(rel);
        continue;
      }
      final taken = await File(abs).exists() || await Directory(abs).exists();
      if (taken) {
        used.add(rel);
        continue;
      }
      await _createEmptyFile(emit, parentRelativeDir: parent, name: name);
      return;
    }
    emit(state.copyWith(errorMessage: 'Untitled の連番を決められません'));
  }

  Future<void> _onCreateFile(
    CodingAssistCreateFileRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final name = _sanitizeEntryName(event.name);
    if (name == null) {
      emit(state.copyWith(errorMessage: 'ファイル名が不正です'));
      return;
    }
    await _createEmptyFile(
      emit,
      parentRelativeDir: event.parentRelativeDir,
      name: name,
    );
  }

  Future<void> _onCreateFlowFile(
    CodingAssistCreateFlowFileRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final ensured = CodingFlowFile.ensureExtension(event.name);
    final name = _sanitizeEntryName(ensured);
    if (name == null || !CodingFlowFile.isFlowPath(name)) {
      emit(state.copyWith(errorMessage: 'フロー図のファイル名が不正です'));
      return;
    }
    await _createEmptyFile(
      emit,
      parentRelativeDir: event.parentRelativeDir,
      name: name,
      initialContent: CodingFlowFile.emptyContent(),
    );
  }

  Future<void> _createEmptyFile(
    Emitter<CodingAssistState> emit, {
    required String parentRelativeDir,
    required String name,
    String initialContent = '',
  }) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final safeName = _sanitizeEntryName(name);
    if (safeName == null) {
      emit(state.copyWith(errorMessage: 'ファイル名が不正です'));
      return;
    }
    final parent = _normalizeRelDir(parentRelativeDir);
    final rel = parent.isEmpty ? safeName : '$parent/$safeName';
    final resolved = _resolveWorkspaceFile(rel);
    if (resolved == null) {
      emit(state.copyWith(errorMessage: '作成できません: $rel'));
      return;
    }
    final place = resolved.location;
    final wsPath = resolved.workspacePath;
    try {
      final file = File(place.absolute);
      if (await file.exists() || await Directory(place.absolute).exists()) {
        emit(state.copyWith(errorMessage: '既に存在します: $wsPath'));
        return;
      }
      await file.parent.create(recursive: true);
      final isFlow = CodingFlowFile.isFlowPath(wsPath);
      final body = initialContent.isEmpty && isFlow
          ? CodingFlowFile.emptyContent()
          : initialContent;
      await file.writeAsString(body);
      // 走査対象外拡張子でもツリーに出す（明示作成したファイルは必ず載せる）。
      final scanned = await _scanWorkspace(place.rootPath);
      final index = _ensureIndexedFile(scanned, place.innerRelative);
      final withIndex = _withFolderIndex(state, place.rootPath, index);
      final alreadyOpen = state.openTabs.any((t) => t.relativePath == wsPath);
      emit(
        withIndex.copyWith(
          openTabs: alreadyOpen
              ? state.openTabs
              : [
                  ...state.openTabs,
                  CodingOpenTab(
                    relativePath: wsPath,
                    content: body,
                    flowDiagram: isFlow,
                  ),
                ],
          activeTabPath: wsPath,
          bumpEditorBufferEpoch: !alreadyOpen,
          workspaceStatusMessage: '作成: $wsPath',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'ファイル作成失敗: $e'));
    }
  }

  Future<void> _onCreateFolder(
    CodingAssistCreateFolderRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final name = _sanitizeEntryName(event.name);
    if (name == null) {
      emit(state.copyWith(errorMessage: 'フォルダ名が不正です'));
      return;
    }
    final parent = _normalizeRelDir(event.parentRelativeDir);
    final rel = parent.isEmpty ? name : '$parent/$name';
    final resolved = _resolveWorkspaceFile(rel);
    if (resolved == null) {
      emit(state.copyWith(errorMessage: '作成できません: $rel'));
      return;
    }
    final place = resolved.location;
    final wsPath = resolved.workspacePath;
    try {
      final dir = Directory(place.absolute);
      if (await dir.exists() || await File(place.absolute).exists()) {
        emit(state.copyWith(errorMessage: '既に存在します: $wsPath'));
        return;
      }
      await dir.create(recursive: true);
      final scanned = await _scanWorkspace(place.rootPath);
      final withIndex = _withFolderIndex(state, place.rootPath, scanned);
      emit(
        withIndex.copyWith(
          workspaceStatusMessage: 'フォルダ作成: $wsPath',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'フォルダ作成失敗: $e'));
    }
  }

  Future<void> _onMovePath(
    CodingAssistMovePathRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final source = event.sourceRelativePath.replaceAll('\\', '/').trim();
    final targetDir = _normalizeRelDir(event.targetDirectoryRelativePath);
    if (source.isEmpty) return;

    final baseName = p.basename(source);
    final srcLoc = _locationOf(source);
    final destParent = targetDir.isEmpty
        ? _locationOf('')
        : _locationOf(targetDir);
    if (srcLoc == null || destParent == null) {
      emit(state.copyWith(errorMessage: '移動先が分かりません'));
      return;
    }
    if (CodingWorkspaceSession.compareKey(srcLoc.rootPath) !=
        CodingWorkspaceSession.compareKey(destParent.rootPath)) {
      emit(state.copyWith(errorMessage: 'フォルダをまたぐ移動はできません'));
      return;
    }
    final destInner = destParent.innerRelative.isEmpty
        ? baseName
        : '${destParent.innerRelative}/$baseName';
    final destRel = state.workspaceFolders.length > 1
        ? CodingWorkspaceSession.qualify(
            state.workspaceFolders,
            destParent.folder,
            destInner,
          )
        : destInner;
    if (source == destRel) return;

    if (event.sourceIsDirectory) {
      if (targetDir == source || targetDir.startsWith('$source/')) {
        emit(state.copyWith(errorMessage: '自分自身の中には移動できません'));
        return;
      }
    }

    final srcParent = _normalizeRelDir(p.dirname(source));
    if (srcParent == targetDir) return;

    final srcAbs = srcLoc.absolute;
    final destAbs = p.join(destParent.rootPath, destInner);
    try {
      if (await File(destAbs).exists() || await Directory(destAbs).exists()) {
        emit(state.copyWith(errorMessage: '移動先に同名が既にあります: $destRel'));
        return;
      }
      await Directory(p.dirname(destAbs)).create(recursive: true);
      if (event.sourceIsDirectory) {
        await Directory(srcAbs).rename(destAbs);
      } else {
        await File(srcAbs).rename(destAbs);
      }
      try {
        await CodingUnsavedBackup.move(
          workspaceRoot: srcLoc.rootPath,
          fromInner: srcLoc.innerRelative,
          toInner: destInner,
        );
      } catch (_) {}

      final nextTabs = <CodingOpenTab>[
        for (final tab in state.openTabs)
          if (event.sourceIsDirectory &&
              (tab.relativePath == source ||
                  tab.relativePath.startsWith('$source/')))
            tab.copyWith(
              relativePath: destRel + tab.relativePath.substring(source.length),
            )
          else if (!event.sourceIsDirectory && tab.relativePath == source)
            tab.copyWith(relativePath: destRel)
          else
            tab,
      ];
      String? active = state.activeTabPath;
      if (active != null) {
        if (event.sourceIsDirectory &&
            (active == source || active.startsWith('$source/'))) {
          active = destRel + active.substring(source.length);
        } else if (!event.sourceIsDirectory && active == source) {
          active = destRel;
        }
      }

      final index = await _scanWorkspace(destParent.rootPath);
      final placed = _withFolderIndex(state, destParent.rootPath, index);
      final previousExpansion = state.folderExpansion;
      final nextExpansion = event.sourceIsDirectory
          ? CodingFolderExpansion.movePrefix(
              remembered: previousExpansion,
              from: source,
              to: destRel,
            )
          : null;
      emit(
        placed.copyWith(
          openTabs: nextTabs,
          activeTabPath: active,
          clearActiveTab: active == null,
          folderExpansion: nextExpansion,
          workspaceStatusMessage: '移動: $source → $destRel',
          clearError: true,
        ),
      );
      await _persistMovedFolderExpansion(
        workspaceRoot: root,
        previous: previousExpansion,
        next: nextExpansion,
        emit: emit,
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '移動失敗: $e'));
    }
  }

  Future<void> _onRenamePath(
    CodingAssistRenamePathRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final source = event.relativePath.replaceAll('\\', '/').trim();
    if (source.isEmpty) return;
    final newName = _sanitizeEntryName(event.newName);
    if (newName == null) {
      emit(state.copyWith(errorMessage: '名前が不正です'));
      return;
    }
    final srcLoc = _locationOf(source);
    if (srcLoc == null) {
      emit(state.copyWith(errorMessage: '名前を変更できません: $source'));
      return;
    }
    final parentInner = srcLoc.innerRelative.contains('/')
        ? p.dirname(srcLoc.innerRelative).replaceAll('\\', '/')
        : '';
    final destInner = parentInner.isEmpty || parentInner == '.'
        ? newName
        : '$parentInner/$newName';
    final destRel = state.workspaceFolders.length > 1
        ? CodingWorkspaceSession.qualify(
            state.workspaceFolders,
            srcLoc.folder,
            destInner,
          )
        : destInner;
    if (source == destRel) return;

    final srcAbs = srcLoc.absolute;
    final destAbs = p.join(srcLoc.rootPath, destInner);
    try {
      if (await File(destAbs).exists() || await Directory(destAbs).exists()) {
        emit(state.copyWith(errorMessage: '同名が既にあります: $destRel'));
        return;
      }
      if (event.isDirectory) {
        await Directory(srcAbs).rename(destAbs);
      } else {
        await File(srcAbs).rename(destAbs);
      }
      try {
        await CodingUnsavedBackup.move(
          workspaceRoot: srcLoc.rootPath,
          fromInner: srcLoc.innerRelative,
          toInner: destInner,
        );
      } catch (_) {}

      final nextTabs = <CodingOpenTab>[
        for (final tab in state.openTabs)
          if (event.isDirectory &&
              (tab.relativePath == source ||
                  tab.relativePath.startsWith('$source/')))
            tab.copyWith(
              relativePath: destRel + tab.relativePath.substring(source.length),
            )
          else if (!event.isDirectory && tab.relativePath == source)
            tab.copyWith(
              relativePath: destRel,
              imagePreview: codingIsPreviewImagePath(destRel),
              flowDiagram: CodingFlowFile.isFlowPath(destRel),
            )
          else
            tab,
      ];
      String? active = state.activeTabPath;
      if (active != null) {
        if (event.isDirectory &&
            (active == source || active.startsWith('$source/'))) {
          active = destRel + active.substring(source.length);
        } else if (!event.isDirectory && active == source) {
          active = destRel;
        }
      }

      final index = await _scanWorkspace(srcLoc.rootPath);
      final placed = _withFolderIndex(state, srcLoc.rootPath, index);
      final previousExpansion = state.folderExpansion;
      final nextExpansion = event.isDirectory
          ? CodingFolderExpansion.movePrefix(
              remembered: previousExpansion,
              from: source,
              to: destRel,
            )
          : null;
      emit(
        placed.copyWith(
          openTabs: nextTabs,
          activeTabPath: active,
          clearActiveTab: active == null,
          folderExpansion: nextExpansion,
          workspaceStatusMessage: 'Rename: $source → $destRel',
          clearError: true,
        ),
      );
      await _persistMovedFolderExpansion(
        workspaceRoot: root,
        previous: previousExpansion,
        next: nextExpansion,
        emit: emit,
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Rename 失敗: $e'));
    }
  }

  Future<void> _onDeletePath(
    CodingAssistDeletePathRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final root = state.workspaceRoot;
    if (root == null) return;
    final rel = event.relativePath.replaceAll('\\', '/').trim();
    if (rel.isEmpty) return;
    final located = _locationOf(rel);
    if (located == null) {
      emit(state.copyWith(errorMessage: '削除できません: $rel'));
      return;
    }
    final abs = located.absolute;
    try {
      if (event.isDirectory) {
        final dir = Directory(abs);
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } else {
        final file = File(abs);
        if (await file.exists()) {
          await file.delete();
        }
      }
      try {
        await CodingUnsavedBackup.delete(
          workspaceRoot: located.rootPath,
          innerRelative: located.innerRelative,
        );
      } catch (_) {}

      final nextTabs = state.openTabs.where((tab) {
        if (event.isDirectory) {
          return tab.relativePath != rel &&
              !tab.relativePath.startsWith('$rel/');
        }
        return tab.relativePath != rel;
      }).toList();
      String? active = state.activeTabPath;
      if (active != null) {
        final removed = event.isDirectory
            ? (active == rel || active.startsWith('$rel/'))
            : active == rel;
        if (removed) {
          active = nextTabs.isEmpty ? null : nextTabs.last.relativePath;
        }
      }

      final index = await _scanWorkspace(located.rootPath);
      final placed = _withFolderIndex(state, located.rootPath, index);
      final previousExpansion = state.folderExpansion;
      final nextExpansion = event.isDirectory
          ? CodingFolderExpansion.removePrefix(
              remembered: previousExpansion,
              directory: rel,
            )
          : null;
      emit(
        placed.copyWith(
          openTabs: nextTabs,
          activeTabPath: active,
          clearActiveTab: active == null,
          folderExpansion: nextExpansion,
          workspaceStatusMessage: 'Delete: $rel',
          clearError: true,
        ),
      );
      _syncUnsavedBackupTimer();
      await _persistMovedFolderExpansion(
        workspaceRoot: root,
        previous: previousExpansion,
        next: nextExpansion,
        emit: emit,
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Delete 失敗: $e'));
    }
  }

  Future<void> _onGitAdd(
    CodingAssistGitAddRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final located = _locationOf(event.relativePath);
    if (located == null) {
      emit(
        state.copyWith(errorMessage: 'git add できません: ${event.relativePath}'),
      );
      return;
    }
    try {
      await CodingGit.add(
        workspaceRoot: located.rootPath,
        relativePath: located.innerRelative,
      );
      emit(
        state.copyWith(
          workspaceStatusMessage: 'git add: ${event.relativePath}',
          clearError: true,
        ),
      );
    } on CodingGitException catch (e) {
      emit(state.copyWith(errorMessage: e.message));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'git add 失敗: $e'));
    }
  }

  static String _normalizeRelDir(String raw) {
    var s = raw.replaceAll('\\', '/').trim();
    if (s == '.' || s == '/') return '';
    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    if (s.endsWith('/')) s = s.substring(0, s.length - 1);
    if (s == '.') return '';
    return s;
  }

  /// パス区切りや `..` を含まない単一セグメント名のみ許可。
  static String? _sanitizeEntryName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return null;
    if (name.contains('/') || name.contains('\\')) return null;
    if (name == '.' || name == '..') return null;
    if (name.contains('..')) return null;
    return name;
  }

  Future<void> _reloadLogInvestigateMeta(
    Emitter<CodingAssistState> emit,
  ) async {
    try {
      await _logStore.ensureRoot();
      final index = await _logStore.loadIndex();
      final queries = await _logStore.loadQueries();
      emit(
        state.copyWith(
          selectedLogPackId: index.selectedPackId,
          logPackSummaries: index.packs,
          logSavedQueries: queries,
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: 'ログ調査の読込に失敗: $e'));
    }
  }

  Future<void> _onAgentPaneModeChanged(
    CodingAssistAgentPaneModeChanged event,
    Emitter<CodingAssistState> emit,
  ) async {
    if (state.isGenerating) return;
    final next = event.logInvestigate
        ? LogInvestigateAgentPaneMode.logInvestigate
        : LogInvestigateAgentPaneMode.coding;
    if (next == state.agentPaneMode) return;

    if (state.isLogInvestigateMode) {
      _parkedLogThread = state.thread;
      _parkedLogDraft = state.draft;
    } else {
      _parkedCodingThread = state.thread;
      _parkedCodingDraft = state.draft;
    }

    if (next == LogInvestigateAgentPaneMode.logInvestigate) {
      var logThread = _parkedLogThread;
      logThread ??= CodingThread(
        id: const Uuid().v4(),
        title: CodingThread.placeholderTitle,
        workspaceRootPath: _logInvestigateWorkspaceKey,
        messages: const [],
        updatedAt: DateTime.now(),
      );
      emit(
        state.copyWith(
          agentPaneMode: next,
          thread: logThread,
          draft: _parkedLogDraft,
          bumpDraftEpoch: true,
          clearAppliedPromptActions: true,
          pendingPatches: const [],
          isHistoryOpen: false,
          clearError: true,
        ),
      );
      await _reloadLogInvestigateMeta(emit);
    } else {
      final codingThread = _parkedCodingThread ?? state.thread;
      emit(
        state.copyWith(
          agentPaneMode: next,
          thread: codingThread,
          draft: _parkedCodingDraft,
          bumpDraftEpoch: true,
          clearAppliedPromptActions: true,
          isHistoryOpen: false,
          clearError: true,
        ),
      );
    }
  }

  Future<void> _onLogPackImport(
    CodingAssistLogPackImportRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    emit(state.copyWith(agentStatusMessage: 'ログを取り込み中…', clearError: true));
    try {
      final meta = await _logStore.importExport(
        filePath: event.filePath,
        name: event.name,
      );
      final index = await _logStore.loadIndex();
      final queries = await _logStore.loadQueries();
      emit(
        state.copyWith(
          selectedLogPackId: meta.id,
          logPackSummaries: index.packs,
          logSavedQueries: queries,
          agentStatusMessage: '取り込み完了: ${meta.name}（${meta.chunkCount} 件）',
        ),
      );
    } catch (e) {
      emit(state.copyWith(errorMessage: '取り込み失敗: $e', clearAgentStatus: true));
    }
  }

  Future<void> _onLogPackSelected(
    CodingAssistLogPackSelected event,
    Emitter<CodingAssistState> emit,
  ) async {
    final id = event.packId.trim();
    if (id.isEmpty) return;
    final index = await _logStore.loadIndex();
    await _logStore.saveIndex(
      LogInvestigateIndex(selectedPackId: id, packs: index.packs),
    );
    emit(state.copyWith(selectedLogPackId: id, clearError: true));
  }

  Future<void> _onLogSavedQueryRun(
    CodingAssistLogSavedQueryRunRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final q = state.logSavedQueries
        .where((e) => e.id == event.queryId)
        .firstOrNull;
    if (q == null) {
      emit(state.copyWith(errorMessage: '定型クエリが見つかりません'));
      return;
    }
    final packId = state.selectedLogPackId;
    if (packId == null || packId.isEmpty) {
      emit(state.copyWith(errorMessage: 'Pack を選択してください'));
      return;
    }
    final range = LogInvestigateStore.resolveRelativeTime(q.relativeTimeRange);
    final result = await logInvestigateRetrieve(
      store: _logStore,
      packId: packId,
      query: q.query,
      level: q.level,
      logStream: q.logStream,
      from: range.from?.toIso8601String(),
      to: range.to?.toIso8601String(),
    );
    final draft =
        '【定型調査: ${q.name}】\nクエリ: ${q.query}\n\n$result\n\n上記の結果を日本語で要約・解説してください。';
    emit(state.copyWith(draft: draft, bumpDraftEpoch: true, clearError: true));
  }

  Future<void> _onLogSavedQuerySave(
    CodingAssistLogSavedQuerySaveRequested event,
    Emitter<CodingAssistState> emit,
  ) async {
    final name = event.name.trim();
    final query = event.query.trim();
    if (name.isEmpty || query.isEmpty) {
      emit(state.copyWith(errorMessage: '名前とクエリを入力してください'));
      return;
    }
    final now = DateTime.now().toUtc();
    await _logStore.saveQuery(
      LogSavedQuery(
        id: '',
        name: name,
        query: query,
        relativeTimeRange: event.relativeTimeRange,
        level: event.level,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final queries = await _logStore.loadQueries();
    emit(
      state.copyWith(
        logSavedQueries: queries,
        agentStatusMessage: '定型クエリを保存しました',
        clearError: true,
      ),
    );
  }
}

/// 同一パスの自動再提案の上限に達し、再提案しないカードに残す理由。
const _reproposeLimitMessage =
    '同一パスの自動再提案の上限に達したため、自動では出し直しません。'
    '内容を確認し、カードの「現状で再提案」を押してください。';

enum _CodingReproposeKind {
  generic,
  addExists,
  addOrEmpty,
  addReviseExisting,
  addChooseNewPath,
}

// uuid package may not exist - use simple id if needed
class Uuid {
  const Uuid();
  String v4() {
    final r = Random.secure();
    final bytes = List<int>.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String h(int b) => b.toRadixString(16).padLeft(2, '0');
    final b = bytes.map(h).join();
    return '${b.substring(0, 8)}-${b.substring(8, 12)}-${b.substring(12, 16)}-'
        '${b.substring(16, 20)}-${b.substring(20, 32)}';
  }
}
