import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/web_proxy_settings.dart';
import '../../../../injection.dart';
import '../../../../routes.dart';
import '../../../../theme.dart';
import '../../../generative_ai/domain/gemma_mtp_draft.dart';
import '../../../generative_ai/domain/mmproj_companion.dart';
import '../../../oss_licenses/presentation/open_oss_licenses_page.dart';
import '../../data/datasources/custom_llm_models_local_datasource.dart';
import '../../domain/entities/coding_llm_backend.dart';
import '../../domain/entities/custom_llm_model.dart';
import '../../domain/entities/local_llm_connection_settings.dart';
import '../../domain/entities/strata_connection_settings.dart';
import '../bloc/api_settings_bloc.dart';
import '../bloc/api_settings_event.dart';
import '../bloc/api_settings_state.dart';

/// エンジン設定画面（画面ID: S11）。
/// llama.cpp／Strata／Dart SDK パス／PlatformIO の pio
class ApiSettingsPage extends StatelessWidget {
  const ApiSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<ApiSettingsBloc>()..add(const ApiSettingsStarted()),
      child: const _ApiSettingsView(),
    );
  }
}

class _ApiSettingsView extends StatefulWidget {
  const _ApiSettingsView();

  @override
  State<_ApiSettingsView> createState() => _ApiSettingsViewState();
}

class _ApiSettingsViewState extends State<_ApiSettingsView> {
  final _localLlmHostController = TextEditingController();
  final _localLlmPortController = TextEditingController();
  final _strataHostController = TextEditingController();
  final _strataPortController = TextEditingController();
  final _strataCliPathController = TextEditingController();
  final _strataRunConfigController = TextEditingController();
  final _strataModelIdController = TextEditingController();
  final _dartSdkPathController = TextEditingController();
  final _pioPathController = TextEditingController();
  final _proxyHostController = TextEditingController();
  final _proxyPortController = TextEditingController();
  final _proxyUsernameController = TextEditingController();
  final _proxyPasswordController = TextEditingController();
  final _proxyBypassController = TextEditingController();
  bool _proxyPasswordVisible = false;
  List<CustomLlmModel> _customModels = const [];

  List<CustomLlmModel> get _targetModels => [
        for (final model in _customModels)
          if (!GemmaMtpDraft.isDraftFileName(model.ggufFileName) &&
              !MmprojCompanion.isMmprojFileName(model.ggufFileName))
            model,
      ];

  bool _controllersHydrated = false;

  @override
  void initState() {
    super.initState();
    _loadCustomModels();
  }

  Future<void> _loadCustomModels() async {
    final list = await getIt<CustomLlmModelsLocalDataSource>().list();
    if (!mounted) return;
    setState(() => _customModels = list);
  }

  @override
  void dispose() {
    _localLlmHostController.dispose();
    _localLlmPortController.dispose();
    _strataHostController.dispose();
    _strataPortController.dispose();
    _strataCliPathController.dispose();
    _strataRunConfigController.dispose();
    _strataModelIdController.dispose();
    _dartSdkPathController.dispose();
    _pioPathController.dispose();
    _proxyHostController.dispose();
    _proxyPortController.dispose();
    _proxyUsernameController.dispose();
    _proxyPasswordController.dispose();
    _proxyBypassController.dispose();
    super.dispose();
  }

  void _hydrateControllers(ApiSettingsState state) {
    if (_controllersHydrated || state.isLoading) return;
    final localLlm = state.settings.localLlm;
    final strata = state.settings.strata;
    _localLlmHostController.text = localLlm.host;
    _localLlmPortController.text = state.localLlmPortText;
    _strataHostController.text = strata.host;
    _strataPortController.text = state.strataPortText;
    _strataCliPathController.text = strata.cliPath;
    _strataRunConfigController.text = strata.runConfigPath;
    _strataModelIdController.text = strata.modelId;
    _dartSdkPathController.text = state.settings.dartSdkPath;
    _pioPathController.text = state.settings.pioPath;
    final proxy = state.settings.webProxy;
    _proxyHostController.text = proxy.host;
    _proxyPortController.text = state.webProxyPortText;
    _proxyUsernameController.text = proxy.username;
    _proxyPasswordController.text = proxy.password;
    _proxyBypassController.text = proxy.bypass;
    _controllersHydrated = true;
  }

  String? _codingModelDropdownValue(LocalLlmConnectionSettings local) {
    return _dropdownValue(
      enabled: local.usesCustomCodingModel,
      id: local.codingCustomModelId,
      fileName: local.codingCustomGgufFileName,
    );
  }

  /// 下書き係（mtp-*.gguf）は会話モデルにしない。
  String? _dropdownValue({
    required bool enabled,
    required String? id,
    required String? fileName,
  }) {
    if (!enabled) return null;
    final file = fileName?.trim() ?? '';
    if (GemmaMtpDraft.isDraftFileName(file) ||
        MmprojCompanion.isMmprojFileName(file)) {
      return null;
    }
    final modelId = id?.trim() ?? '';
    if (modelId.isNotEmpty && _targetModels.any((m) => m.id == modelId)) {
      return 'custom:$modelId';
    }
    final byFile = _targetModels.where((m) => m.ggufFileName == file);
    if (byFile.isNotEmpty) return 'custom:${byFile.first.id}';
    return 'custom_orphan';
  }

  List<DropdownMenuItem<String>> _modelDropdownItems({
    required bool orphan,
    required String orphanLabel,
  }) {
    return [
      for (final m in _targetModels)
        DropdownMenuItem(
          value: 'custom:${m.id}',
          child: Text(m.label),
        ),
      if (orphan)
        DropdownMenuItem(
          value: 'custom_orphan',
          child: Text('$orphanLabel（未登録）'),
        ),
    ];
  }

  void _onCodingModelKeySelected(
    BuildContext context,
    String? key,
  ) {
    if (key == null || key == 'custom_orphan') return;
    if (!key.startsWith('custom:')) return;
    final id = key.substring('custom:'.length);
    final model = _targetModels.where((m) => m.id == id).firstOrNull;
    if (model == null) return;
    context.read<ApiSettingsBloc>().add(
          ApiSettingsLocalLlmCodingCustomModelChanged(model),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ApiSettingsBloc, ApiSettingsState>(
      listenWhen: (previous, current) =>
          (previous.saveSucceeded != current.saveSucceeded &&
              current.saveSucceeded) ||
          (previous.infoMessage != current.infoMessage &&
              current.infoMessage != null) ||
          (previous.isLoading && !current.isLoading) ||
          previous.settings.localLlm.host != current.settings.localLlm.host ||
          previous.settings.localLlm.port != current.settings.localLlm.port ||
          previous.settings.strata.host != current.settings.strata.host ||
          previous.settings.strata.port != current.settings.strata.port,
      listener: (context, state) {
        _hydrateControllers(state);

        if (_controllersHydrated &&
            _localLlmHostController.text != state.settings.localLlm.host) {
          _localLlmHostController.text = state.settings.localLlm.host;
        }
        if (_controllersHydrated &&
            _localLlmPortController.text != state.localLlmPortText) {
          _localLlmPortController.text = state.localLlmPortText;
        }
        if (_controllersHydrated &&
            _strataHostController.text != state.settings.strata.host) {
          _strataHostController.text = state.settings.strata.host;
        }
        if (_controllersHydrated &&
            _strataPortController.text != state.strataPortText) {
          _strataPortController.text = state.strataPortText;
        }

        if (state.saveSucceeded) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.infoMessage ?? '接続設定を保存しました'),
            ),
          );
          context.pop(true);
          context.read<ApiSettingsBloc>().add(
                const ApiSettingsSaveMessageConsumed(),
              );
          return;
        }

        if (state.infoMessage != null && !state.isSaving) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(state.infoMessage!)));
          context.read<ApiSettingsBloc>().add(
            const ApiSettingsSaveMessageConsumed(),
          );
          context.read<ApiSettingsBloc>().add(
                const ApiSettingsSaveMessageConsumed(),
              );
        }
      },
      builder: (context, state) {
        _hydrateControllers(state);

        return PopScope(
          canPop: !state.isSaving,
          child: Stack(
            children: [
              Scaffold(
                body: state.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Material(
                            color: AppColors.of(context).dialogSurface,
                            child: ListTile(
                              leading: IconButton(
                                tooltip: '戻る',
                                icon: const Icon(Icons.arrow_back),
                                onPressed: state.isSaving
                                    ? null
                                    : () => context.pop(),
                              ),
                              title: const Text(
                                'エンジン設定',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: const Text(
                                '接続・API設定（llama.cpp / Strata）',
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildBackendSection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildLocalLlmSection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildStrataSection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildDartSdkSection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildPioSection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildWebProxySection(context, state),
                                  const SizedBox(height: 24),
                                  const Divider(),
                                  const SizedBox(height: 24),
                                  _buildAboutSection(context),
                                  const SizedBox(height: 24),
                                  Row(
                                    children: [
                                      FilledButton(
                                        onPressed: state.isSaving
                                            ? null
                                            : () => context
                                                .read<ApiSettingsBloc>()
                                                .add(
                                                  const ApiSettingsSaveRequested(),
                                                ),
                                        child: state.isSaving
                                            ? const SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : const Text('保存'),
                                      ),
                                      const SizedBox(width: 12),
                                      OutlinedButton(
                                        onPressed: state.isSaving
                                            ? null
                                            : () => context
                                                .read<ApiSettingsBloc>()
                                                .add(
                                                  const ApiSettingsConnectionTestRequested(),
                                                ),
                                        child: const Text('接続テスト'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (state.isSaving)
                const Positioned.fill(
                  child: _ServerRestartBlockingOverlay(),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBackendSection(BuildContext context, ApiSettingsState state) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Agent バックエンド', style: textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'S16 Agent が使う推論エンジンを選びます。'
          '保存時に選んだ方だけ起動し、もう一方は停止します。'
          'llama.cpp は既定ポート ${LocalLlmPresets.defaultPort}、'
          'Strata は既定ポート ${StrataPresets.defaultPort} です。',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'コーディング Agent の接続先',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<CodingLlmBackend>(
              value: state.settings.codingBackend,
              isExpanded: true,
              items: [
                for (final backend in CodingLlmBackend.values)
                  DropdownMenuItem(
                    value: backend,
                    child: Text(backend.label),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                context.read<ApiSettingsBloc>().add(
                      ApiSettingsCodingBackendChanged(value),
                    );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocalLlmSection(BuildContext context, ApiSettingsState state) {
    final local = state.settings.localLlm;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('生成AI（llama.cpp・ローカル）', style: textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'コーディングアシスト用のモデル・コンテキスト長を設定します。'
          '既定ポートは ${LocalLlmPresets.defaultPort}。衝突時のみ変更（自動探索しません）。',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text(
          local.enabled
              ? (local.isConfigured
                  ? '状態: 使用する（設定済）→ ${local.baseUrl}'
                  : '状態: 使用する（コーディング用モデル未設定）')
              : '状態: 使用しない',
          style: textTheme.bodySmall?.copyWith(
            color: local.enabled ? null : colorScheme.error,
          ),
        ),
        if (state.localLlmConnectionError != null) ...[
          const SizedBox(height: 8),
          Text(
            state.localLlmConnectionError!,
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ],
        if (local.enabled && !local.usesCustomCodingModel) ...[
          const SizedBox(height: 8),
          Text(
            'コーディング用モデルが未設定です。「モデルを追加…」から GGUF を取り込んでください。'
            ' モデルのライセンス・利用条件は利用者自身の責任で確認してください。',
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ] else if (state.modelFileMissing) ...[
          const SizedBox(height: 8),
          Text(
            'コーディング用 GGUF が見つかりません（${local.resolvedCodingModelLabel}）。'
            ' LMCode/local_llm/models/ に配置してください。',
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ] else if (state.modelResolvedPath != null) ...[
          const SizedBox(height: 8),
          Text(
            'コーディング用: ${state.modelResolvedPath}',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('ローカルLLMを使用する'),
          subtitle: Text(
            local.enabled
                ? 'llama-server でコーディングアシストを生成します'
                : 'ローカル LLM を使いません（コーディング Agent は無効）',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          value: local.enabled,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsLocalLlmEnabledChanged(value),
              ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _localLlmHostController,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsLocalLlmHostChanged(value),
              ),
          decoration: InputDecoration(
            labelText: local.enabled ? 'ベースURL *' : 'ベースURL（任意）',
            hintText: LocalLlmPresets.defaultHost,
            helperText:
                'ホストのみ（ポートは下欄）。例: ${LocalLlmPresets.defaultHost}',
            errorText: state.localLlmHostError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _localLlmPortController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsLocalLlmPortChanged(value),
              ),
          decoration: InputDecoration(
            labelText: local.enabled ? 'ポート *' : 'ポート（任意）',
            hintText: '${LocalLlmPresets.defaultPort}',
            helperText: '既定 ${LocalLlmPresets.defaultPort}。衝突時のみ変更',
            errorText: state.localLlmPortError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'コーディング用モデル',
            helperText:
                'コーディングアシスト専用。9B~14B 級推奨。切替時に再起動。'
                '同じフォルダの mtp-*.gguf は対応する本体と自動で併用',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _codingModelDropdownValue(local),
              isExpanded: true,
              hint: Text(
                _targetModels.isEmpty
                    ? 'モデルを追加してください'
                    : LocalLlmPresets.unsetModelLabel,
              ),
              items: _modelDropdownItems(
                orphan: local.usesCustomCodingModel &&
                    _codingModelDropdownValue(local) == 'custom_orphan',
                orphanLabel: local.resolvedCodingModelLabel,
              ),
              onChanged: local.enabled
                  ? (value) => _onCodingModelKeySelected(context, value)
                  : null,
            ),
          ),
        ),
        
        const SizedBox(height: 12),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'コーディング用コンテキスト長',
            helperText: '既定 131072（128k） 最低でも32768 (32k)推奨',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: LocalLlmPresets.contextSizeOptions
                      .contains(local.codingContextSize)
                  ? local.codingContextSize
                  : LocalLlmPresets.defaultCodingContextSize,
              isExpanded: true,
              items: [
                for (final size in LocalLlmPresets.contextSizeOptions)
                  DropdownMenuItem(
                    value: size,
                    child: Text('$size'),
                  ),
              ],
              onChanged: local.enabled
                  ? (value) {
                      if (value == null) return;
                      context.read<ApiSettingsBloc>().add(
                            ApiSettingsLocalLlmCodingContextChanged(value),
                          );
                    }
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 24),

        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final bloc = context.read<ApiSettingsBloc>();
              await context.push(AppRoutes.addLlmModel);
              if (!mounted) return;
              await _loadCustomModels();
              if (!mounted) return;
              bloc.add(const ApiSettingsStarted());
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text('ローカルLLM モデルを追加…'),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildStrataSection(BuildContext context, ApiSettingsState state) {
    final strata = state.settings.strata;
    final agentIsStrata =
        state.settings.codingBackend == CodingLlmBackend.strata;
    final strataActive = agentIsStrata || strata.enabled;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Strata（ローカル API）', style: textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'OpenAI／Anthropic 互換 API。GUI ではなく `strata serve` をアプリから起動し、'
          '終了時に連動停止します。既定ポートは ${StrataPresets.defaultPort}'
          '（llama の ${LocalLlmPresets.defaultPort} とずらしています）。'
          ' Agent バックエンドが Strata のときは自動で ON になり、llama は停止します。',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text(
          agentIsStrata
              ? '状態: Agent 接続先 → ${strata.baseUrl}'
              : strata.enabled
                  ? '状態: 使用する → ${strata.baseUrl}'
                  : '状態: 使用しない（Agent が llama.cpp のとき停止）',
          style: textTheme.bodySmall?.copyWith(
            color: strataActive ? null : colorScheme.onSurfaceVariant,
          ),
        ),
        if (state.strataCliPathResolved != null) ...[
          const SizedBox(height: 8),
          Text(
            'CLI: ${state.strataCliPathResolved}',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (state.strataRunConfigResolved != null) ...[
          const SizedBox(height: 4),
          Text(
            'run config: ${state.strataRunConfigResolved}',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (strataActive &&
            state.strataCliPathResolved == null &&
            strata.cliPath.trim().isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'strata CLI が見つかりません。Strata.app の導入、または CLI パスを指定してください。',
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Strata を使用する'),
          subtitle: Text(
            agentIsStrata
                ? 'Agent バックエンドが Strata のため常に ON（保存で llama を停止）'
                : strata.enabled
                    ? '設定は保持しますが、Agent が llama.cpp のときは起動しません'
                    : 'Agent を Strata にすると自動で ON になります',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          value: agentIsStrata ? true : strata.enabled,
          onChanged: agentIsStrata
              ? null
              : (value) => context.read<ApiSettingsBloc>().add(
                    ApiSettingsStrataEnabledChanged(value),
                  ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _strataHostController,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsStrataHostChanged(value),
              ),
          decoration: InputDecoration(
            labelText: strataActive ? 'ベースURL *' : 'ベースURL（任意）',
            hintText: StrataPresets.defaultHost,
            errorText: state.strataHostError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _strataPortController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsStrataPortChanged(value),
              ),
          decoration: InputDecoration(
            labelText: strataActive ? 'ポート *' : 'ポート（任意）',
            hintText: '${StrataPresets.defaultPort}',
            helperText:
                '既定 ${StrataPresets.defaultPort}（llama と別ポート）。衝突時のみ変更',
            errorText: state.strataPortError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _strataModelIdController,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsStrataModelIdChanged(value),
              ),
          decoration: InputDecoration(
            labelText: 'model ID（任意）',
            hintText: StrataPresets.fallbackModelId,
            helperText: '空＝run config の model_name、または strata',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _strataCliPathController,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsStrataCliPathChanged(value),
              ),
          decoration: const InputDecoration(
            labelText: 'strata CLI パス（任意）',
            hintText: '/Applications/Strata.app/.../bin/strata',
            helperText: '空＝Strata.app 同梱 CLI を自動探索',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _strataRunConfigController,
          onChanged: (value) => context.read<ApiSettingsBloc>().add(
                ApiSettingsStrataRunConfigPathChanged(value),
              ),
          decoration: const InputDecoration(
            labelText: 'run config パス（任意）',
            hintText: '~/.local/share/strata/install/strata-….json',
            helperText: '空＝導入済みモデルから自動選択',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildDartSdkSection(BuildContext context, ApiSettingsState state) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'コーディング自動補完 : Flutter',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Dart／Flutter SDK パス（空＝PATH から dart を探索）',
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _dartSdkPathController,
                decoration: InputDecoration(
                  hintText: Platform.isWindows
                      ? r'例: C:\Users\you\Documents\flutter\bin'
                      : '例: /Users/you/flutter/bin',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (value) => context.read<ApiSettingsBloc>().add(
                      ApiSettingsDartSdkPathChanged(value),
                    ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final dir = await FilePicker.getDirectoryPath(
                  dialogTitle: 'Dart／Flutter SDK を選択',
                );
                if (dir == null || !context.mounted) return;
                _dartSdkPathController.text = dir;
                context.read<ApiSettingsBloc>().add(
                      ApiSettingsDartSdkPathChanged(dir),
                    );
              },
              child: const Text('参照…'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPioSection(BuildContext context, ApiSettingsState state) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'コーディング : PlatformIO',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'pio の実行ファイル（空欄なら ~/.platformio/penv/bin/pio があればそれを使い、'
          '無ければシェルの PATH の pio）。ビルド・書き込み・シリアル・補完用の compiledb で使います。'
          '保存すると次の操作から反映されます。llama-server は再起動しません。',
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pioPathController,
                decoration: InputDecoration(
                  hintText: Platform.isWindows
                      ? r'例: C:\Users\you\.platformio\penv\Scripts\pio.exe'
                      : '例: /Users/you/.platformio/penv/bin/pio',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (value) => context.read<ApiSettingsBloc>().add(
                      ApiSettingsPioPathChanged(value),
                    ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final picked = await FilePicker.pickFiles(
                  dialogTitle: 'pio 実行ファイルを選択',
                  type: FileType.any,
                  allowMultiple: false,
                );
                final path = picked?.files.single.path;
                if (path == null || !context.mounted) return;
                _pioPathController.text = path;
                context.read<ApiSettingsBloc>().add(
                      ApiSettingsPioPathChanged(path),
                    );
              },
              child: const Text('参照…'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWebProxySection(BuildContext context, ApiSettingsState state) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final proxy = state.settings.webProxy;
    final bloc = context.read<ApiSettingsBloc>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Web 取得（プロキシ）',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Agent の Web 参照（URL 取得・ライブラリ docs・コミュニティ検索・'
          'レジストリ確認）で使うプロキシです。'
          'llama-server／Strata など localhost への通信には使いません。',
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'プロキシ方式',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<WebProxyMode>(
              value: proxy.mode,
              isExpanded: true,
              items: [
                for (final mode in WebProxyMode.values)
                  DropdownMenuItem(value: mode, child: Text(mode.label)),
              ],
              onChanged: (value) {
                if (value == null) return;
                bloc.add(ApiSettingsWebProxyModeChanged(value));
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          switch (proxy.mode) {
            WebProxyMode.environment =>
              '環境変数 HTTPS_PROXY／HTTP_PROXY／NO_PROXY を参照します。'
                  'Finder／Dock から起動した macOS アプリには環境変数が渡らないため、'
                  'プロキシが必要な場合は「手動で指定」を選んでください。',
            WebProxyMode.direct => '環境変数があっても無視し、直接インターネットへ接続します。',
            WebProxyMode.manual =>
              'HTTP プロキシ（HTTPS は CONNECT 経由）を指定します。SOCKS／PAC には未対応です。',
          },
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        if (proxy.isManual) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _proxyHostController,
            onChanged: (value) =>
                bloc.add(ApiSettingsWebProxyHostChanged(value)),
            decoration: InputDecoration(
              labelText: 'プロキシのホスト *',
              hintText: 'proxy.example.com',
              helperText: 'http://host:port 形式で貼り付けても可（ホスト／ポートに分解）',
              errorText: state.webProxyHostError,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _proxyPortController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (value) =>
                bloc.add(ApiSettingsWebProxyPortChanged(value)),
            decoration: InputDecoration(
              labelText: 'ポート *',
              hintText: '${WebProxySettings.defaultPort}',
              errorText: state.webProxyPortError,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _proxyUsernameController,
            onChanged: (value) =>
                bloc.add(ApiSettingsWebProxyUsernameChanged(value)),
            decoration: InputDecoration(
              labelText: 'ユーザー名（認証が必要な場合のみ）',
              errorText: state.webProxyAuthError,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _proxyPasswordController,
            obscureText: !_proxyPasswordVisible,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (value) =>
                bloc.add(ApiSettingsWebProxyPasswordChanged(value)),
            decoration: InputDecoration(
              labelText: 'パスワード',
              helperText: 'キーチェーン等のセキュアストレージに保存します',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _proxyPasswordVisible ? '隠す' : '表示',
                icon: Icon(
                  _proxyPasswordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () => setState(
                  () => _proxyPasswordVisible = !_proxyPasswordVisible,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _proxyBypassController,
            minLines: 1,
            maxLines: 3,
            onChanged: (value) =>
                bloc.add(ApiSettingsWebProxyBypassChanged(value)),
            decoration: const InputDecoration(
              labelText: 'プロキシを経由しない宛先（任意）',
              hintText: 'intranet.example.com, .corp.local',
              helperText:
                  'カンマ／空白区切り。ホスト名・.ドメイン接尾辞・IP（CIDR 不可）。'
                  'localhost／127.0.0.1 は常に直接接続',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: state.isSaving || state.isTestingWebProxy
                ? null
                : () => bloc.add(const ApiSettingsWebProxyTestRequested()),
            icon: state.isTestingWebProxy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.network_check, size: 18),
            label: const Text('プロキシ接続テスト'),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '入力中の設定（未保存でも可）で https://example.com/ に接続して確認します。'
          '保存後は llama-server を再起動せずに反映されます。',
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildAboutSection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'このアプリについて',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => openOssLicensesPage(context),
            icon: const Icon(Icons.balance_outlined, size: 18),
            label: const Text('OSSライセンスを表示'),
          ),
        ),
      ],
    );
  }
}

/// 保存〜llama-server 起動確認完了まで、シェル全体（サイドバー含む）を操作不可にする。
class _ServerRestartBlockingOverlay extends StatelessWidget {
  const _ServerRestartBlockingOverlay();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AbsorbPointer(
      child: ColoredBox(
        color: colors.dialogBarrier,
        child: Center(
          child: Card(
            color: colors.dialogSurface,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'llama-server を反映しています…',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '起動確認またはエラーになるまでお待ちください',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.contentMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
