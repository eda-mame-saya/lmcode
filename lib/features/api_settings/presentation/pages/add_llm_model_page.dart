import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../injection.dart';
import '../../../generative_ai/data/local_llm_client.dart';
import '../../../generative_ai/data/local_llm_server_launcher.dart';
import '../../../generative_ai/domain/gemma_mtp_draft.dart';
import '../../../generative_ai/domain/mmproj_companion.dart';
import '../../data/datasources/custom_llm_models_local_datasource.dart';
import '../../domain/entities/custom_llm_model.dart';
import '../../domain/usecases/get_connection_settings.dart';
import '../../domain/usecases/save_connection_settings.dart';

/// S11 配下: ユーザー GGUF の取り込み。
class AddLlmModelPage extends StatefulWidget {
  const AddLlmModelPage({super.key});

  @override
  State<AddLlmModelPage> createState() => _AddLlmModelPageState();
}

class _AddLlmModelPageState extends State<AddLlmModelPage> {
  final _nameController = TextEditingController();
  String? _pickedPath;
  String? _pickedFileName;
  var _busy = false;
  String? _error;
  String? _info;
  List<CustomLlmModel> _models = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final list = await getIt<CustomLlmModelsLocalDataSource>().list();
    if (!mounted) return;
    setState(() => _models = list);
  }

  Future<void> _pickFile() async {
    setState(() {
      _error = null;
      _info = null;
    });
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['gguf'],
      withData: false,
      dialogTitle: 'GGUF モデルを選択',
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final path = file.path;
    if (path == null || path.isEmpty) {
      setState(() => _error = 'ファイルパスを取得できませんでした');
      return;
    }
    if (!path.toLowerCase().endsWith('.gguf')) {
      setState(() => _error = 'GGUF ファイルのみ取り込めます');
      return;
    }
    setState(() {
      _pickedPath = path;
      _pickedFileName = file.name;
      if (_nameController.text.trim().isEmpty) {
        final stem = file.name
            .replaceAll(RegExp(r'\.gguf$', caseSensitive: false), '');
        _nameController.text = stem;
      }
    });
  }

  Future<void> _import({required bool selectAfter}) async {
    final path = _pickedPath;
    if (path == null) {
      setState(() => _error = '先に GGUF ファイルを選択してください');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final ds = getIt<CustomLlmModelsLocalDataSource>();
      final model = await ds.importGguf(
        sourcePath: path,
        label: _nameController.text,
      );
      final isDraft = GemmaMtpDraft.isDraftFileName(model.ggufFileName);
      final isMmproj = MmprojCompanion.isMmprojFileName(model.ggufFileName);
      if (selectAfter && !isDraft && !isMmproj) {
        final current = await getIt<GetConnectionSettings>()();
        await getIt<SaveConnectionSettings>()(
          current.copyWith(
            localLlm: current.localLlm.withCustomCodingModel(
              id: model.id,
              label: model.label,
              ggufFileName: model.ggufFileName,
              imageInputEnabled: model.imageInputEnabled,
              mmprojFileName: model.mmprojFileName,
            ),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pickedPath = null;
        _pickedFileName = null;
        _info = isDraft
            ? '「${model.label}」を下書き係として配置しました。'
                '対応する Gemma 4 本体を選ぶと、起動時に自動で併用します'
            : isMmproj
            ? '「${model.label}」を画像投影（mmproj）として配置しました。'
                '会話用モデルの「画像入力」をオンにすると使います'
            : selectAfter
                ? '「${model.label}」を取り込み、コーディング用モデルにしました'
                    '（エンジン設定で保存すると再起動されます）'
                : '「${model.label}」を取り込みました';
      });
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  Future<void> _setImageInput(CustomLlmModel model, bool enabled) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      var next = model.copyWith(imageInputEnabled: enabled);
      if (enabled) {
        final names = await getIt<LocalLlmServerLauncher>().siblingGgufFileNames(
          model.ggufFileName,
        );
        final options = MmprojCompanion.candidates(
          targetFileName: model.ggufFileName,
          siblingFileNames: names,
        );
        var picked = MmprojCompanion.selectFileName(
          targetFileName: model.ggufFileName,
          siblingFileNames: names,
          rememberedFileName: model.mmprojFileName,
        );
        if (picked == null) {
          if (options.isEmpty) {
            if (!mounted) return;
            setState(() {
              _busy = false;
              _error = '同じフォルダに mmproj の GGUF がありません。'
                  'mmproj-BF16.gguf などを本体の横に置いてからオンにしてください';
            });
            return;
          }
          if (!mounted) return;
          picked = await _pickMmproj(options);
          if (picked == null) {
            if (!mounted) return;
            setState(() => _busy = false);
            return;
          }
        }
        next = next.copyWith(mmprojFileName: picked);
      }
      await getIt<CustomLlmModelsLocalDataSource>().update(next);
      final restarted = await _syncRunningModel(next);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info = enabled
            ? '「${next.label}」の画像入力をオンにしました'
                '（${next.mmprojFileName}）${restarted ? '。サーバを再起動しました' : ''}'
            : '「${next.label}」の画像入力をオフにしました'
                '${restarted ? '。サーバを再起動しました' : ''}';
      });
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  Future<bool> _syncRunningModel(CustomLlmModel model) async {
    final current = await getIt<GetConnectionSettings>()();
    final llm = current.localLlm;
    final active = llm.codingCustomModelId == model.id ||
        (llm.codingCustomGgufFileName != null &&
            llm.codingCustomGgufFileName == model.ggufFileName);
    if (!active) return false;
    final next = llm.withCustomCodingModel(
      id: model.id,
      label: model.label,
      ggufFileName: model.ggufFileName,
      imageInputEnabled: model.imageInputEnabled,
      mmprojFileName: model.mmprojFileName,
    );
    await getIt<SaveConnectionSettings>()(current.copyWith(localLlm: next));
    if (!next.isCodingUsable) return false;
    await getIt<LocalLlmServerLauncher>().applySettings(
      settings: next.forServer(),
      previous: llm.forServer(),
      isHealthy: getIt<LocalLlmClient>().isReachable,
      onStatus: (message) {
        if (!mounted) return;
        setState(() => _info = message);
      },
    );
    return true;
  }

  Future<String?> _pickMmproj(List<String> options) {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text('mmproj を選択'),
          children: [
            for (final name in options)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, name),
                child: Text(name),
              ),
          ],
        );
      },
    );
  }

  String _modelSubtitle(CustomLlmModel model) {
    if (GemmaMtpDraft.isDraftFileName(model.ggufFileName)) {
      return '${model.ggufFileName}（MTP 下書き係）';
    }
    if (MmprojCompanion.isMmprojFileName(model.ggufFileName)) {
      return '${model.ggufFileName}（画像投影）';
    }
    if (!model.imageInputEnabled) return model.ggufFileName;
    final mmproj = model.mmprojFileName?.trim() ?? '';
    return '${model.ggufFileName}\n画像入力: ${mmproj.isEmpty ? '未選択' : mmproj}';
  }

  bool _isConversationModel(CustomLlmModel model) {
    return !GemmaMtpDraft.isDraftFileName(model.ggufFileName) &&
        !MmprojCompanion.isMmprojFileName(model.ggufFileName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconButton(
              tooltip: '戻る',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.pop(true),
            ),
            title: Text('モデルを追加', style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: 8),
          Text(
            '独自の GGUF をアプリの models フォルダへ取り込み、エンジン設定のモデル一覧から選べます。'
            'mtp- で始まるファイルは Gemma 4 の下書き係、'
            'mmproj で始まるファイルは画像投影です。どちらも会話モデルにはしません。',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'ライセンスについて: 取り込み・利用するモデルのライセンス・利用条件は、'
                '各ユーザーご自身の責任で確認・遵守してください。'
                '本アプリはモデルの権利関係を保証しません。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.folder_open),
            label: Text(
              _pickedFileName == null
                  ? 'GGUF ファイルを選択'
                  : '選択中: $_pickedFileName',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: '表示名',
              hintText: '例: 社内向け 7B',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : () => _import(selectAfter: false),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('取り込む'),
              ),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _import(selectAfter: true),
                child: const Text('取り込んで選択する'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (_info != null) ...[
            const SizedBox(height: 12),
            Text(_info!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 28),
          Text('登録済みカスタムモデル', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_models.isEmpty)
            Text(
              'まだありません',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final m in _models)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.label),
                isThreeLine: m.imageInputEnabled && _isConversationModel(m),
                subtitle: Text(_modelSubtitle(m)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isConversationModel(m)) ...[
                      const Text('画像'),
                      Switch(
                        value: m.imageInputEnabled,
                        onChanged: _busy
                            ? null
                            : (value) => _setImageInput(m, value),
                      ),
                      if (m.imageInputEnabled)
                        IconButton(
                          tooltip: 'mmproj を選び直す',
                          onPressed: _busy
                              ? null
                              : () => _setImageInput(
                                  m.copyWith(clearMmprojFileName: true),
                                  true,
                                ),
                          icon: const Icon(Icons.tune),
                        ),
                    ],
                    IconButton(
                      tooltip: '一覧から削除（ファイルは残ります）',
                      onPressed: _busy
                          ? null
                          : () async {
                              await getIt<CustomLlmModelsLocalDataSource>()
                                  .remove(m.id);
                              await _reload();
                            },
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
