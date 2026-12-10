import '../../api_settings/domain/entities/coding_llm_backend.dart';
import '../../api_settings/domain/usecases/get_connection_settings.dart';
import 'coding_llm_sidecar_coordinator.dart';
import 'local_llm_server_launcher.dart';
import 'strata_server_launcher.dart';

/// アプリ起動〜終了までのローカル LLM サイドカー実行意図。
///
/// S11 の `enabled` とは独立。停止しても設定は残し、プロセスだけ止める。
class CodingLlmSidecarSession {
  CodingLlmSidecarSession({
    required GetConnectionSettings getConnectionSettings,
    required CodingLlmSidecarCoordinator coordinator,
  })  : _getConnectionSettings = getConnectionSettings,
        _coordinator = coordinator;

  final GetConnectionSettings _getConnectionSettings;
  final CodingLlmSidecarCoordinator _coordinator;

  /// ユーザーがこのセッションでサイドカーを動かしたいか。
  bool wantRunning = false;

  /// ヘルス待ち成功などで利用可能か。
  bool isReady = false;

  /// 設定どおりにサイドカーを起動する。成功時 [isReady] を更新する。
  Future<CodingLlmSidecarApplyResult> start({
    void Function(String message)? onStatus,
    void Function(Duration remaining)? onHealthCountdown,
    bool waitForHealth = true,
  }) async {
    wantRunning = true;
    final settings = await _getConnectionSettings();
    final result = await _coordinator.apply(
      settings: settings,
      onStatus: onStatus,
      onHealthCountdown: onHealthCountdown,
      waitForHealth: waitForHealth,
    );
    isReady = _readyFrom(result, settings.codingBackend);
    return result;
  }

  /// 所有プロセスを止める。設定の enabled は変えない。
  Future<void> stop({void Function(String message)? onStatus}) async {
    wantRunning = false;
    isReady = false;
    onStatus?.call('ローカルLLMを停止しています…');
    try {
      await LocalLlmServerLauncher.stopOwnedProcess();
    } catch (_) {}
    try {
      await StrataServerLauncher.stopOwnedProcess();
    } catch (_) {}
    onStatus?.call('ローカルLLMを停止しました');
  }

  /// S11 保存など、外部で `apply` した結果をセッションへ反映する。
  void markFromApply({
    required CodingLlmSidecarApplyResult result,
    required CodingLlmBackend backend,
  }) {
    wantRunning = true;
    isReady = _readyFrom(result, backend);
  }

  static bool _readyFrom(
    CodingLlmSidecarApplyResult result,
    CodingLlmBackend backend,
  ) {
    return switch (backend) {
      CodingLlmBackend.llamaCpp => result.llamaReady,
      CodingLlmBackend.strata => result.strataReady,
    };
  }
}
