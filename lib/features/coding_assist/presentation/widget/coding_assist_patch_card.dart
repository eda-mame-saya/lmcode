part of '../pages/coding_assist_page.dart';

/// Update のうち削除行がなく追加だけ → 新規関数挿入案。
bool codingAssistIsNewFunctionInsertPatch(CodingProposedPatch patch) {
  if (patch.isAddFile) return false;
  return CodingPatchApplier.isInsertOnlyPatch(patch);
}

/// 人手の「選択範囲を置換」用。先頭 hunk の **+ 行**（修正後）。取れないときは緩和フォールバック。
String? codingAssistPatchReplacementBody(CodingProposedPatch patch) {
  if (patch.isAddFile) {
    final addBody =
        CodingPatchApplier.addFileContent(patch) ??
        patch.newSnippet?.replaceAll('\r\n', '\n');
    if (addBody != null && addBody.isNotEmpty) return addBody;
  }
  if (patch.rawDiff.trim().isNotEmpty) {
    final changed = CodingPatchApplier.firstHunkInsertedContent(patch.rawDiff);
    if (changed != null && changed.isNotEmpty) return changed;
    final first = CodingPatchApplier.firstHunkNewContent(patch.rawDiff);
    if (first != null && first.isNotEmpty) return first;
    final loose = _looseReplacementFromRawDiff(patch.rawDiff);
    if (loose != null && loose.isNotEmpty) return loose;
  }
  final fromSnippet = patch.newSnippet?.replaceAll('\r\n', '\n');
  if (fromSnippet != null && fromSnippet.isNotEmpty) return fromSnippet;
  return null;
}

/// hunk 解析に失敗したとき用。`+` 行、無ければヘッダ／`-` 以外をコードとして拾う。
String? _looseReplacementFromRawDiff(String rawDiff) {
  final lines = rawDiff.replaceAll('\r\n', '\n').split('\n');
  final plus = <String>[];
  final plain = <String>[];
  for (final line in lines) {
    if (line.startsWith('***')) continue;
    if (line.startsWith('@@')) continue;
    if (line.startsWith('--- ') || line.startsWith('+++ ')) continue;
    if (line.startsWith('diff ') || line.startsWith('index ')) continue;
    if (line.trimRight() == '```' || line.startsWith('```')) continue;
    if (line.startsWith('-')) continue;
    if (line.startsWith('+')) {
      plus.add(line.substring(1));
      continue;
    }
    // +/- 無しの提案: 先頭スペースはインデントとして残す（文脈行として捨てない）
    if (line.trim().isEmpty) {
      if (plus.isNotEmpty) plus.add('');
      if (plain.isNotEmpty) plain.add('');
      continue;
    }
    plain.add(line);
  }
  String joinTrim(List<String> xs) {
    while (xs.isNotEmpty && xs.last.isEmpty) {
      xs.removeLast();
    }
    return xs.join('\n');
  }

  if (plus.isNotEmpty) {
    final t = joinTrim(plus);
    if (t.isNotEmpty) return t;
  }
  if (plain.isNotEmpty) {
    final t = joinTrim(plain);
    if (t.isNotEmpty) return t;
  }
  return null;
}

/// カード表示用。先頭 hunk の -/+ だけ（修正項目の一覧）。
String? codingAssistPatchChangedItemsPreview(CodingProposedPatch patch) {
  if (patch.isAddFile) return null;
  if (patch.rawDiff.trim().isEmpty) return null;
  return CodingPatchApplier.firstHunkChangedLinesPreview(patch.rawDiff);
}

/// カード差分プレビュー用。取れないときは置換本文を追加側だけに載せる。
CodingPatchDiffPreview? codingAssistPatchDiffPreview(
  CodingProposedPatch patch,
) {
  // staged は適用前後の本文差を正とする（hunk の `-` 省略でも削除行を出す）。
  final before = patch.stagedBeforeContent;
  final after = patch.stagedAfterContent;
  if (patch.isStaged && before != null && after != null) {
    final preview = CodingInlineDiff.changePreview(
      CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: before,
        afterContent: after,
      ),
    );
    if (!preview.isEmpty) {
      return CodingPatchDiffPreview(
        deletedLines: preview.deletedLines,
        insertedLines: preview.insertedLines,
      );
    }
  }
  if (patch.rawDiff.trim().isNotEmpty) {
    final fromHunk = CodingPatchApplier.firstHunkDiffPreview(patch.rawDiff);
    if (fromHunk != null && !fromHunk.isEmpty) {
      // hunk に削除が無くても oldSnippet があれば削除側として出す。
      if (fromHunk.deletedLines.isEmpty &&
          !patch.isAddFile &&
          (patch.oldSnippet?.trim().isNotEmpty ?? false)) {
        return CodingPatchDiffPreview(
          deletedLines: patch.oldSnippet!.replaceAll('\r\n', '\n').split('\n'),
          insertedLines: fromHunk.insertedLines,
        );
      }
      return fromHunk;
    }
  }
  if (patch.isAddFile) {
    final add =
        CodingPatchApplier.addFileContent(patch) ??
        patch.newSnippet?.replaceAll('\r\n', '\n');
    if (add != null && add.isNotEmpty) {
      return CodingPatchDiffPreview(
        deletedLines: const [],
        insertedLines: add.split('\n'),
      );
    }
  }
  final body = codingAssistPatchReplacementBody(patch);
  if (body != null && body.isNotEmpty) {
    final old = patch.oldSnippet?.replaceAll('\r\n', '\n');
    return CodingPatchDiffPreview(
      deletedLines: (old != null && old.trim().isNotEmpty)
          ? old.split('\n')
          : const [],
      insertedLines: body.split('\n'),
    );
  }
  return null;
}

/// Patch／作成カード一覧。既定は閉じ、新しいカードが付いたら自動で開く。
class _PatchCardListFold extends StatefulWidget {
  const _PatchCardListFold({
    required this.threadId,
    required this.patches,
    required this.onReplaceSelection,
    required this.onInsertAtSuggestedLine,
  });

  final String? threadId;
  final List<CodingProposedPatch> patches;
  final Future<void> Function(CodingProposedPatch patch) onReplaceSelection;
  final Future<void> Function(CodingProposedPatch patch) onInsertAtSuggestedLine;

  @override
  State<_PatchCardListFold> createState() => _PatchCardListFoldState();
}

class _PatchCardListFoldState extends State<_PatchCardListFold> {
  bool _expanded = false;
  String? _threadId;
  Set<String> _knownIds = const {};

  @override
  void initState() {
    super.initState();
    _threadId = widget.threadId;
    _knownIds = widget.patches.map((p) => p.id).toSet();
  }

  @override
  void didUpdateWidget(covariant _PatchCardListFold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIds = widget.patches.map((p) => p.id).toSet();
    if (widget.threadId != _threadId) {
      _threadId = widget.threadId;
      _expanded = false;
      _knownIds = nextIds;
      return;
    }
    final added = nextIds.difference(_knownIds);
    if (added.isNotEmpty) {
      _expanded = true;
    }
    _knownIds = nextIds;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.patches.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final total = widget.patches.length;
    final openCount = widget.patches
        .where(
          (p) =>
              p.status == CodingPatchStatus.pending ||
              p.status == CodingPatchStatus.staged,
        )
        .length;
    final badge = '要確認 $openCount／全 $total';
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.35;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.subtleBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(
                      _expanded ? Icons.expand_more : Icons.chevron_right,
                      size: 18,
                      color: colors.contentMuted,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'カード一覧',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colors.contentMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        badge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.contentForeground,
                        ),
                      ),
                    ),
                    if (openCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$openCount',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              const Divider(height: 1),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  shrinkWrap: true,
                  itemCount: widget.patches.length,
                  itemBuilder: (context, index) {
                    final patch = widget.patches[index];
                    return _PatchCard(
                      patch: patch,
                      onReplaceSelection: widget.onReplaceSelection,
                      onInsertAtSuggestedLine:
                          widget.onInsertAtSuggestedLine,
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PatchCard extends StatelessWidget {
  const _PatchCard({
    required this.patch,
    required this.onReplaceSelection,
    required this.onInsertAtSuggestedLine,
  });
  final CodingProposedPatch patch;
  final Future<void> Function(CodingProposedPatch patch) onReplaceSelection;
  final Future<void> Function(CodingProposedPatch patch)
  onInsertAtSuggestedLine;

  @override
  Widget build(BuildContext context) {
    final isCreate = patch.isAddFile;
    final isInsert = !isCreate && codingAssistIsNewFunctionInsertPatch(patch);
    final isApplied = patch.status == CodingPatchStatus.applied;
    final isStaged = patch.isStaged;
    final insertLine = patch.suggestedInsertLine;
    final hasLine = insertLine != null && insertLine > 0;
    final hasContext = isInsert && CodingPatchApplier.hasLocatingContext(patch);
    final hasLocation = !isInsert || CodingPatchApplier.hasInsertLocation(patch);
    final title = isCreate
        ? 'ファイル作成案'
        : isInsert
        ? '新規挿入案'
        : '修正ソース案';
    final diffCaption = isCreate
        ? '追加プレビュー'
        : isInsert
        ? (hasContext
              ? '追加プレビュー（前後文脈で位置指定）'
              : hasLine
              ? '追加プレビュー（$insertLine 行目へ挿入）'
              : '追加プレビュー（位置未指定）')
        : '差分プレビュー';
    final diff = codingAssistPatchDiffPreview(patch);
    final stagedBefore = patch.stagedBeforeContent;
    final stagedAfter = patch.stagedAfterContent;
    // staged は変更塊ごとに Keep／Undo できるよう hunk 単位で見せる。
    final stagedHunks = isStaged && stagedBefore != null && stagedAfter != null
        ? CodingInlineDiff.hunks(
            beforeContent: stagedBefore,
            afterContent: stagedAfter,
          )
        : const <CodingInlineDiffHunk>[];
    final multiHunk = stagedHunks.length > 1;
    final source = codingAssistPatchReplacementBody(patch);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  if (isStaged)
                    Text(
                      'エディタで確認中',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.tertiary,
                      ),
                    )
                  else if (isApplied)
                    Text(
                      '適用済み',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              isCreate ? '作成先: ${patch.relativePath}' : patch.relativePath,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (isStaged) ...[
              const SizedBox(height: 2),
              Text(
                multiHunk
                    ? 'エディタに仮適用済み（変更 ${stagedHunks.length} 箇所）。箇所ごとに Keep／Undo、または一括で操作'
                    : patch.stagedHighlightStart != null &&
                        patch.stagedHighlightEnd != null
                    ? 'エディタに仮適用済み（${patch.stagedHighlightStart}-${patch.stagedHighlightEnd} 行）。Keep で確定、Undo で戻す'
                    : 'エディタに仮適用済み。Keep で確定、Undo で戻す',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else if (isInsert) ...[
              const SizedBox(height: 2),
              Text(
                hasContext
                    ? (hasLine
                          ? '位置: 前後文脈で特定（参考: 挿入行 $insertLine）'
                          : '位置: 前後文脈で特定（クラス／関数の直前など）')
                    : hasLine
                    ? '挿入行: $insertLine（この行の先頭に挿入）'
                    : '位置未指定: 前後文脈または挿入行が無いため適用できません',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: hasLocation ? null : scheme.error,
                ),
              ),
            ] else if (patch.suggestedReplaceStart != null &&
                patch.suggestedReplaceEnd != null) ...[
              const SizedBox(height: 2),
              Text(
                '置換範囲ヒント: ${patch.suggestedReplaceStart}-${patch.suggestedReplaceEnd} 行'
                '（本文一致失敗時のみ使用。新規提案では不要）',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 4),
            if (stagedHunks.isNotEmpty)
              _PatchHunkListPane(patchId: patch.id, hunks: stagedHunks)
            else if (diff != null)
              _PatchDiffPreviewPane(caption: diffCaption, diff: diff)
            else
              SizedBox(
                height: 200,
                child: SingleChildScrollView(
                  child: SelectableText(
                    source ?? patch.rawDiff,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            if (patch.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  patch.errorMessage!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (isStaged) ...[
                  FilledButton(
                    onPressed: () => context.read<CodingAssistBloc>().add(
                      CodingAssistKeepStagedPatchRequested(patch.id),
                    ),
                    child: Text(multiHunk ? 'すべて Keep' : 'Keep'),
                  ),
                  OutlinedButton(
                    onPressed: () => context.read<CodingAssistBloc>().add(
                      CodingAssistUndoStagedPatchRequested(patch.id),
                    ),
                    child: Text(multiHunk ? 'すべて Undo' : 'Undo'),
                  ),
                ] else if (isApplied) ...[
                  OutlinedButton(
                    onPressed: () => context.read<CodingAssistBloc>().add(
                      CodingAssistRejectPatchRequested(patch.id),
                    ),
                    child: const Text('閉じる'),
                  ),
                ] else if (isCreate) ...[
                  if (patch.errorMessage == codingAddFileExistsMessage) ...[
                    FilledButton(
                      onPressed: () => context.read<CodingAssistBloc>().add(
                        CodingAssistAddFileConflictChoiceRequested(
                          patch.id,
                          CodingAddFileConflictChoice.reviseExisting,
                        ),
                      ),
                      child: const Text('既存を修正'),
                    ),
                    FilledButton.tonal(
                      onPressed: () => context.read<CodingAssistBloc>().add(
                        CodingAssistAddFileConflictChoiceRequested(
                          patch.id,
                          CodingAddFileConflictChoice.chooseNewPath,
                        ),
                      ),
                      child: const Text('別パスで作成'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: () => context.read<CodingAssistBloc>().add(
                        CodingAssistApproveCreateFileRequested(patch.id),
                      ),
                      child: const Text('作成'),
                    ),
                  OutlinedButton(
                    onPressed: () => context.read<CodingAssistBloc>().add(
                      CodingAssistRejectPatchRequested(patch.id),
                    ),
                    child: const Text('却下'),
                  ),
                ] else ...[
                  if (isInsert) ...[
                    if (hasContext)
                      FilledButton(
                        onPressed: () => context.read<CodingAssistBloc>().add(
                          CodingAssistApplyPatchRequested(patch.id),
                        ),
                        child: const Text('エディタに適用'),
                      )
                    else if (hasLine)
                      FilledButton(
                        onPressed: () => onInsertAtSuggestedLine(patch),
                        child: Text('$insertLine 行目に挿入'),
                      ),
                    if (!hasLocation)
                      FilledButton(
                        onPressed: () => context.read<CodingAssistBloc>().add(
                          CodingAssistReproposePatchRequested(patch.id),
                        ),
                        child: const Text('位置付きで再提案'),
                      ),
                  ] else
                    FilledButton(
                      onPressed: () => context.read<CodingAssistBloc>().add(
                        CodingAssistApplyPatchRequested(patch.id),
                      ),
                      child: const Text('エディタに適用'),
                    ),
                  OutlinedButton(
                    onPressed: () => context.read<CodingAssistBloc>().add(
                      CodingAssistRejectPatchRequested(patch.id),
                    ),
                    child: const Text('却下'),
                  ),
                  if (!isInsert)
                    TextButton(
                      onPressed: () => onReplaceSelection(patch),
                      child: const Text('選択範囲を置換'),
                    ),
                  if (!isInsert || hasLocation)
                    TextButton(
                      onPressed: () => context.read<CodingAssistBloc>().add(
                        CodingAssistReproposePatchRequested(patch.id),
                      ),
                      child: const Text('現状で再提案'),
                    ),
                ],
                if (source != null && source.isNotEmpty)
                  TextButton(
                    onPressed: () => _copyPatchSource(context, source),
                    child: const Text('ソースをコピー'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _copyPatchSource(BuildContext context, String source) async {
  await Clipboard.setData(ClipboardData(text: source));
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('ソースをコピーしました')));
}

/// 仮適用中の差分を変更塊（hunk）ごとに並べ、箇所別に Keep／Undo できる。
class _PatchHunkListPane extends StatelessWidget {
  const _PatchHunkListPane({required this.patchId, required this.hunks});

  final String patchId;
  final List<CodingInlineDiffHunk> hunks;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: colors.subtleBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: SelectionArea(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 2),
            itemCount: hunks.length,
            separatorBuilder: (_, _) =>
                Divider(height: 1, color: colors.subtleBorder),
            itemBuilder: (context, index) {
              final hunk = hunks[index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectionContainer.disabled(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 2, 2, 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '変更 ${index + 1}／${hunks.length}（${_hunkLineLabel(hunk)}）',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.contentMuted),
                            ),
                          ),
                          _StagedHunkActions(
                            patchId: patchId,
                            hunkIndex: hunk.index,
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (final line in hunk.deletedLines)
                    _PatchDiffLine(
                      prefix: '-',
                      text: line,
                      background: colors.diffRemoveBackground,
                      foreground: colors.diffRemoveForeground,
                      selectable: false,
                    ),
                  for (final line in hunk.insertedLines)
                    _PatchDiffLine(
                      prefix: '+',
                      text: line,
                      background: colors.diffAddBackground,
                      foreground: colors.diffAddForeground,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// カード内の行色分け差分（Phase 1）。
class _PatchDiffPreviewPane extends StatelessWidget {
  const _PatchDiffPreviewPane({required this.caption, required this.diff});

  final String caption;
  final CodingPatchDiffPreview diff;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          caption,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.contentMuted,
              ),
        ),
        const SizedBox(height: 4),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: colors.subtleBorder),
            borderRadius: BorderRadius.circular(4),
          ),
          child: SizedBox(
            height: 220,
            child: SelectionArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final line in diff.deletedLines)
                      _PatchDiffLine(
                        prefix: '-',
                        text: line,
                        background: colors.diffRemoveBackground,
                        foreground: colors.diffRemoveForeground,
                        selectable: false,
                      ),
                    for (final line in diff.insertedLines)
                      _PatchDiffLine(
                        prefix: '+',
                        text: line,
                        background: colors.diffAddBackground,
                        foreground: colors.diffAddForeground,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PatchDiffLine extends StatelessWidget {
  const _PatchDiffLine({
    required this.prefix,
    required this.text,
    required this.background,
    required this.foreground,
    this.selectable = true,
  });

  final String prefix;
  final String text;
  final Color background;
  final Color foreground;

  /// 追加側だけ選択できる。削除行と `+`／`-` はコピーに含めない。
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: 11,
      height: 1.35,
      color: foreground,
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectionContainer.disabled(child: Text(prefix, style: style)),
        Expanded(child: Text(text, style: style)),
      ],
    );
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: selectable ? row : SelectionContainer.disabled(child: row),
      ),
    );
  }
}
