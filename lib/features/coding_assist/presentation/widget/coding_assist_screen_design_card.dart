part of '../pages/coding_assist_page.dart';

/// 新規か修正かの確認ダイアログを開いているか（二重表示を防ぐ）。
bool _screenDesignDialogOpen = false;

/// 送信前の確認（確認A／質問B）。閉じたら null（キャンセル扱い）。
Future<CodingAssistScreenDesignAnswered?> _showScreenDesignQuestionDialog(
  BuildContext context,
  CodingScreenDesignQuestion question,
) {
  final nextId = question.nextId;
  return showDialog<CodingAssistScreenDesignAnswered>(
    context: context,
    builder: (dialogContext) {
      final reason = question.reason;
      return AlertDialog(
        title: Text(question.confirm ? '画面設計の対象を確認' : '新規ですか、修正ですか'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  question.confirm
                      ? '入力に画面ID・画面名が含まれています。'
                      : '既存の画面と照合できませんでした。',
                ),
                if (reason != null && reason.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    reason,
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 12),
                for (final screen in question.candidates)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(dialogContext).pop(
                        CodingAssistScreenDesignAnswered(
                          modifyScreenId: screen.id,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${screen.id} ${screen.name} を修正',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: nextId == null
                      ? null
                      : () => Navigator.of(
                          dialogContext,
                        ).pop(const CodingAssistScreenDesignAnswered()),
                  child: Text(
                    nextId == null ? '新規（IDの空きがありません）' : '新規の画面として作る（$nextId）',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(
              dialogContext,
            ).pop(const CodingAssistScreenDesignAnswered(cancel: true)),
            child: const Text('キャンセル'),
          ),
        ],
      );
    },
  );
}

/// 画面設計の保存カード一覧。差分カードとは別の枠で、常に見せる。
class _ScreenDesignCardList extends StatelessWidget {
  const _ScreenDesignCardList({required this.cards});

  final List<CodingScreenDesignCard> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: cards.length,
          itemBuilder: (context, index) =>
              _ScreenDesignCard(card: cards[index]),
        ),
      ),
    );
  }
}

class _ScreenDesignCard extends StatelessWidget {
  const _ScreenDesignCard({required this.card});

  final CodingScreenDesignCard card;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final saving = card.status == CodingScreenDesignCardStatus.saving;
    final saved = card.status == CodingScreenDesignCardStatus.saved;
    final rebuild = card.needsListRebuild || card.listBroken;
    final bloc = context.read<CodingAssistBloc>();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '画面設計の保存（${card.kindLabel}） ${card.screenId} ${card.screenName}',
                    style: textTheme.labelMedium,
                  ),
                ),
                if (saved)
                  Text(
                    '保存済み',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  )
                else if (saving)
                  Text('保存中…', style: textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              card.relativePath,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (card.changes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('画面一覧.md への反映', style: textTheme.labelSmall),
              for (final line in card.changes)
                Text('・$line', style: textTheme.bodySmall),
            ],
            if (card.warnings.isNotEmpty) ...[
              const SizedBox(height: 4),
              for (final line in card.warnings)
                Text(
                  '注意: $line',
                  style: textTheme.bodySmall?.copyWith(color: scheme.tertiary),
                ),
            ],
            if (card.listBroken && !saved) ...[
              const SizedBox(height: 4),
              Text(
                '画面一覧.md の表を読めません。作り直して保存するか、手で直してください。',
                style: textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
            if (!saved) ...[
              const SizedBox(height: 4),
              SizedBox(
                height: 180,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: SelectableText(
                        card.fileContent,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (card.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  card.errorMessage!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!saved && !rebuild)
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () => bloc.add(
                            CodingAssistScreenDesignSaveRequested(card.id),
                          ),
                    child: const Text('保存'),
                  ),
                if (!saved && rebuild)
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () => bloc.add(
                            CodingAssistScreenDesignSaveRequested(
                              card.id,
                              rebuildList: true,
                            ),
                          ),
                    child: const Text('一覧を作り直して保存'),
                  ),
                OutlinedButton(
                  onPressed: saving
                      ? null
                      : () => bloc.add(
                          CodingAssistScreenDesignDismissed(card.id),
                        ),
                  child: Text(saved ? '閉じる' : '却下'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
