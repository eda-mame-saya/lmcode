import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/api_settings/domain/entities/local_llm_connection_settings.dart';
import 'package:lmcode/features/coding_assist/presentation/bloc/coding_assist_state.dart';

void main() {
  test('sidecarReady が false なら Agent 利用不可', () {
    const usable = LocalLlmConnectionSettings(
      enabled: true,
      codingCustomModelId: 'm1',
      codingCustomGgufFileName: 'model.gguf',
    );
    expect(usable.isCodingUsable, isTrue);

    const state = CodingAssistState(
      isLoading: false,
      sidecarReady: false,
      localLlm: usable,
    );
    expect(state.isAgentLlmUsable, isFalse);
  });

  test('sidecarReady が true で設定が使えれば Agent 利用可', () {
    const usable = LocalLlmConnectionSettings(
      enabled: true,
      codingCustomModelId: 'm1',
      codingCustomGgufFileName: 'model.gguf',
    );
    const state = CodingAssistState(
      isLoading: false,
      sidecarReady: true,
      localLlm: usable,
    );
    expect(state.isAgentLlmUsable, isTrue);
  });
}
