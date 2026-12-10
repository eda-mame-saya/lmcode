import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/web_http_client.dart';
import '../../../../core/network/web_proxy_settings.dart';
import '../../domain/entities/coding_llm_backend.dart';
import '../../domain/entities/connection_settings.dart';
import '../../domain/entities/generative_ai_provider.dart';
import '../../domain/entities/local_llm_connection_settings.dart';
import '../../domain/entities/strata_connection_settings.dart';

/// 接続設定のローカル永続化。
class ApiSettingsLocalDataSource {
  ApiSettingsLocalDataSource({
    required SharedPreferences preferences,
    FlutterSecureStorage? secureStorage,
  })  : _preferences = preferences,
        _secureStorage = secureStorage;

  final SharedPreferences _preferences;
  final FlutterSecureStorage? _secureStorage;

  static const _prefWebProxyMode = 'web_proxy_mode';
  static const _prefWebProxyHost = 'web_proxy_host';
  static const _prefWebProxyPort = 'web_proxy_port';
  static const _prefWebProxyUsername = 'web_proxy_username';
  static const _prefWebProxyBypass = 'web_proxy_bypass';
  static const _secureWebProxyPassword = 'web_proxy_password';

  static const _prefAiProvider = 'generative_ai_provider';
  static const _prefLocalLlmHost = 'local_llm_host';
  static const _prefLocalLlmPort = 'local_llm_port';
  static const _prefLocalLlmModel = 'local_llm_model_id';
  static const _prefLocalLlmCustomId = 'local_llm_custom_model_id';
  static const _prefLocalLlmCustomLabel = 'local_llm_custom_model_label';
  static const _prefLocalLlmCustomGguf = 'local_llm_custom_gguf_file';
  static const _prefLocalLlmChatModel = 'local_llm_chat_model_id';
  static const _prefLocalLlmChatCustomId = 'local_llm_chat_custom_model_id';
  static const _prefLocalLlmChatCustomLabel = 'local_llm_chat_custom_model_label';
  static const _prefLocalLlmChatCustomGguf = 'local_llm_chat_custom_gguf_file';
  static const _prefLocalLlmContext = 'local_llm_context_size';
  static const _prefLocalLlmThinking = 'local_llm_thinking_enabled';
  static const _prefLocalLlmChatContext = 'local_llm_chat_context_size';
  static const _prefLocalLlmChatThinking = 'local_llm_chat_thinking_enabled';
  static const _prefLocalLlmCodingModel = 'local_llm_coding_model_id';
  static const _prefLocalLlmCodingCustomId = 'local_llm_coding_custom_model_id';
  static const _prefLocalLlmCodingCustomLabel =
      'local_llm_coding_custom_model_label';
  static const _prefLocalLlmCodingCustomGguf = 'local_llm_coding_custom_gguf_file';
  static const _prefLocalLlmCodingContext = 'local_llm_coding_context_size';
  static const _prefLocalLlmCodingThinking = 'local_llm_coding_thinking_enabled';
  static const _prefLocalLlmCodingAutoApply =
      'local_llm_coding_auto_apply_patches';
  static const _prefLocalLlmCodingAutoAllowReadFile =
      'local_llm_coding_auto_allow_read_file';
  static const _prefLocalLlmCodingImageInput =
      'local_llm_coding_image_input';
  static const _prefLocalLlmCodingMmproj = 'local_llm_coding_mmproj_file';
  static const _prefLocalLlmEnabled = 'local_llm_enabled';
  static const _prefDartSdkPath = 'dart_sdk_path';
  static const _prefPioPath = 'pio_path';
  static const _prefCodingBackend = 'coding_llm_backend';
  static const _prefStrataHost = 'strata_host';
  static const _prefStrataPort = 'strata_port';
  static const _prefStrataEnabled = 'strata_enabled';
  static const _prefStrataCliPath = 'strata_cli_path';
  static const _prefStrataRunConfig = 'strata_run_config_path';
  static const _prefStrataModelId = 'strata_model_id';
  static const _prefStrataThinkingEffort = 'strata_thinking_effort';

  Future<ConnectionSettings> load() async {
    const provider = GenerativeAiProvider.localLlm;

    final localHost = _preferences.getString(_prefLocalLlmHost);
    final localPort = _preferences.getInt(_prefLocalLlmPort);
    final localModel = _preferences.getString(_prefLocalLlmModel);
    final localContext = _preferences.getInt(_prefLocalLlmContext);
    final localThinking = _preferences.getBool(_prefLocalLlmThinking);
    final localEnabled = _preferences.getBool(_prefLocalLlmEnabled) ??
        true;

    final localLlm = LocalLlmConnectionSettings.fromStored(
      endpointOrHost: localHost,
      port: localPort,
      codingModelNameOrId: _preferences.getString(_prefLocalLlmCodingModel),
      codingCustomModelId: _preferences.getString(_prefLocalLlmCodingCustomId),
      codingCustomModelLabel:
          _preferences.getString(_prefLocalLlmCodingCustomLabel),
      codingCustomGgufFileName:
          _preferences.getString(_prefLocalLlmCodingCustomGguf),
      codingContextSize: _preferences.getInt(_prefLocalLlmCodingContext),
      codingThinkingEnabled: _preferences.getBool(_prefLocalLlmCodingThinking),
      codingAutoApplyPatches:
          _preferences.getBool(_prefLocalLlmCodingAutoApply),
      codingAutoAllowReadFile:
          _preferences.getBool(_prefLocalLlmCodingAutoAllowReadFile),
      codingImageInputEnabled:
          _preferences.getBool(_prefLocalLlmCodingImageInput),
      codingMmprojFileName: _preferences.getString(_prefLocalLlmCodingMmproj),
      enabled: localEnabled,
      legacyModelNameOrId: localModel,
      legacyCustomModelId: _preferences.getString(_prefLocalLlmCustomId),
      legacyCustomModelLabel: _preferences.getString(_prefLocalLlmCustomLabel),
      legacyCustomGgufFileName: _preferences.getString(_prefLocalLlmCustomGguf),
      legacyChatModelNameOrId: _preferences.getString(_prefLocalLlmChatModel),
      legacyChatCustomModelId:
          _preferences.getString(_prefLocalLlmChatCustomId),
      legacyChatCustomModelLabel:
          _preferences.getString(_prefLocalLlmChatCustomLabel),
      legacyChatCustomGgufFileName:
          _preferences.getString(_prefLocalLlmChatCustomGguf),
      legacyContextSize: localContext,
      legacyThinkingEnabled: localThinking,
    );

    final strata = StrataConnectionSettings.fromStored(
      host: _preferences.getString(_prefStrataHost),
      port: _preferences.getInt(_prefStrataPort),
      enabled: _preferences.getBool(_prefStrataEnabled),
      cliPath: _preferences.getString(_prefStrataCliPath),
      runConfigPath: _preferences.getString(_prefStrataRunConfig),
      modelId: _preferences.getString(_prefStrataModelId),
      thinkingEffort: _preferences.getString(_prefStrataThinkingEffort),
    );

    final webProxy = await loadWebProxy();
    WebProxyRuntime.update(webProxy);

    return ConnectionSettings(
      localLlm: localLlm,
      strata: strata,
      codingBackend: CodingLlmBackend.fromStorage(
        _preferences.getString(_prefCodingBackend),
      ),
      provider: provider,
      dartSdkPath: _preferences.getString(_prefDartSdkPath) ?? '',
      pioPath: _preferences.getString(_prefPioPath) ?? '',
      webProxy: webProxy,
    );
  }

  /// Web 取得用プロキシ設定。パスワードのみセキュアストレージ。
  Future<WebProxySettings> loadWebProxy() async {
    var password = '';
    try {
      password = await _secureStorage?.read(key: _secureWebProxyPassword) ?? '';
    } catch (e) {
      debugPrint('[WebProxy] パスワード読込に失敗: $e');
    }
    return WebProxySettings(
      mode: WebProxyMode.fromStorage(_preferences.getString(_prefWebProxyMode)),
      host: _preferences.getString(_prefWebProxyHost) ?? '',
      port: _preferences.getInt(_prefWebProxyPort) ??
          WebProxySettings.defaultPort,
      username: _preferences.getString(_prefWebProxyUsername) ?? '',
      password: password,
      bypass: _preferences.getString(_prefWebProxyBypass) ?? '',
    );
  }

  Future<void> _saveWebProxy(WebProxySettings proxy) async {
    await _preferences.setString(_prefWebProxyMode, proxy.mode.storageValue);
    await _preferences.setString(_prefWebProxyHost, proxy.host.trim());
    await _preferences.setInt(_prefWebProxyPort, proxy.port);
    await _preferences.setString(_prefWebProxyUsername, proxy.username.trim());
    await _preferences.setString(_prefWebProxyBypass, proxy.bypass.trim());
    try {
      if (proxy.password.isEmpty) {
        await _secureStorage?.delete(key: _secureWebProxyPassword);
      } else {
        await _secureStorage?.write(
          key: _secureWebProxyPassword,
          value: proxy.password,
        );
      }
    } catch (e) {
      debugPrint('[WebProxy] パスワード保存に失敗: $e');
    }
    WebProxyRuntime.update(proxy);
  }

  Future<void> save(ConnectionSettings settings) async {
    await _preferences.setString(
      _prefAiProvider,
      settings.provider.storageValue,
    );
    await _preferences.setString(
      _prefLocalLlmHost,
      settings.localLlm.host.trim(),
    );
    await _preferences.setInt(_prefLocalLlmPort, settings.localLlm.port);
    final llm = settings.localLlm;
    if (llm.usesCustomCodingModel) {
      await _preferences.setString(
        _prefLocalLlmCodingModel,
        'custom:${llm.codingCustomGgufFileName!.trim()}',
      );
      await _preferences.setString(
        _prefLocalLlmCodingCustomId,
        (llm.codingCustomModelId ?? '').trim(),
      );
      await _preferences.setString(
        _prefLocalLlmCodingCustomLabel,
        (llm.codingCustomModelLabel ?? '').trim(),
      );
      await _preferences.setString(
        _prefLocalLlmCodingCustomGguf,
        llm.codingCustomGgufFileName!.trim(),
      );
    } else {
      await _preferences.remove(_prefLocalLlmCodingModel);
      await _preferences.remove(_prefLocalLlmCodingCustomId);
      await _preferences.remove(_prefLocalLlmCodingCustomLabel);
      await _preferences.remove(_prefLocalLlmCodingCustomGguf);
    }
    await _preferences.setInt(
      _prefLocalLlmCodingContext,
      settings.localLlm.codingContextSize,
    );
    await _preferences.setBool(
      _prefLocalLlmCodingThinking,
      settings.localLlm.codingThinkingEnabled,
    );
    await _preferences.setBool(
      _prefLocalLlmCodingAutoApply,
      settings.localLlm.codingAutoApplyPatches,
    );
    await _preferences.setBool(
      _prefLocalLlmCodingAutoAllowReadFile,
      settings.localLlm.codingAutoAllowReadFile,
    );
    await _preferences.setBool(
      _prefLocalLlmCodingImageInput,
      settings.localLlm.codingImageInputEnabled,
    );
    final mmproj = settings.localLlm.codingMmprojFileName?.trim() ?? '';
    if (mmproj.isEmpty) {
      await _preferences.remove(_prefLocalLlmCodingMmproj);
    } else {
      await _preferences.setString(_prefLocalLlmCodingMmproj, mmproj);
    }
    await _preferences.setBool(
      _prefLocalLlmEnabled,
      settings.localLlm.enabled,
    );
    await _preferences.setString(
      _prefCodingBackend,
      settings.codingBackend.storageValue,
    );
    await _preferences.setString(
      _prefStrataHost,
      settings.strata.host.trim(),
    );
    await _preferences.setInt(_prefStrataPort, settings.strata.port);
    await _preferences.setBool(_prefStrataEnabled, settings.strata.enabled);
    await _preferences.setString(
      _prefStrataCliPath,
      settings.strata.cliPath.trim(),
    );
    await _preferences.setString(
      _prefStrataRunConfig,
      settings.strata.runConfigPath.trim(),
    );
    await _preferences.setString(
      _prefStrataModelId,
      settings.strata.modelId.trim(),
    );
    await _preferences.setString(
      _prefStrataThinkingEffort,
      settings.strata.thinkingEffort.storageValue,
    );
    await _preferences.setString(
      _prefDartSdkPath,
      settings.dartSdkPath.trim(),
    );
    await _preferences.setString(
      _prefPioPath,
      settings.pioPath.trim(),
    );
    await _saveWebProxy(settings.webProxy);
    await _preferences.remove(_prefLocalLlmModel);
    await _preferences.remove(_prefLocalLlmCustomId);
    await _preferences.remove(_prefLocalLlmCustomLabel);
    await _preferences.remove(_prefLocalLlmCustomGguf);
    await _preferences.remove(_prefLocalLlmContext);
    await _preferences.remove(_prefLocalLlmThinking);
    await _preferences.remove(_prefLocalLlmChatModel);
    await _preferences.remove(_prefLocalLlmChatCustomId);
    await _preferences.remove(_prefLocalLlmChatCustomLabel);
    await _preferences.remove(_prefLocalLlmChatCustomGguf);
    await _preferences.remove(_prefLocalLlmChatContext);
    await _preferences.remove(_prefLocalLlmChatThinking);
  }
}
