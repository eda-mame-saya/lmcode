import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/api_settings/domain/entities/coding_llm_backend.dart';
import 'package:lmcode/features/api_settings/domain/entities/connection_settings.dart';
import 'package:lmcode/features/api_settings/domain/repositories/api_settings_repository.dart';
import 'package:lmcode/features/api_settings/domain/usecases/get_connection_settings.dart';
import 'package:lmcode/features/generative_ai/data/coding_llm_sidecar_coordinator.dart';
import 'package:lmcode/features/generative_ai/data/coding_llm_sidecar_session.dart';
import 'package:lmcode/features/generative_ai/data/local_llm_client.dart';
import 'package:lmcode/features/generative_ai/data/local_llm_server_launcher.dart';
import 'package:lmcode/features/generative_ai/data/strata_server_launcher.dart';

void main() {
  late CodingLlmSidecarSession session;

  setUp(() {
    session = CodingLlmSidecarSession(
      getConnectionSettings: GetConnectionSettings(_FakeApiSettingsRepository()),
      coordinator: CodingLlmSidecarCoordinator(
        localLlmClient: LocalLlmClient(),
        localLlmServerLauncher: LocalLlmServerLauncher(),
        strataServerLauncher: StrataServerLauncher(),
      ),
    );
  });

  test('初期は wantRunning／isReady とも false', () {
    expect(session.wantRunning, isFalse);
    expect(session.isReady, isFalse);
  });

  test('markFromApply は起動意図と ready を反映する', () {
    session.markFromApply(
      result: const CodingLlmSidecarApplyResult(llamaReady: true),
      backend: CodingLlmBackend.llamaCpp,
    );
    expect(session.wantRunning, isTrue);
    expect(session.isReady, isTrue);

    session.markFromApply(
      result: const CodingLlmSidecarApplyResult(llamaReady: false),
      backend: CodingLlmBackend.llamaCpp,
    );
    expect(session.wantRunning, isTrue);
    expect(session.isReady, isFalse);

    session.markFromApply(
      result: const CodingLlmSidecarApplyResult(strataReady: true),
      backend: CodingLlmBackend.strata,
    );
    expect(session.isReady, isTrue);
  });

  test('stop は wantRunning／isReady を false にする', () async {
    session.wantRunning = true;
    session.isReady = true;
    await session.stop();
    expect(session.wantRunning, isFalse);
    expect(session.isReady, isFalse);
  });
}

class _FakeApiSettingsRepository implements ApiSettingsRepository {
  @override
  Future<ConnectionSettings> getSettings() async => const ConnectionSettings();

  @override
  Future<void> saveSettings(ConnectionSettings settings) async {}
}
