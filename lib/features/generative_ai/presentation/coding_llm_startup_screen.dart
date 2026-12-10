import 'package:flutter/material.dart';

import '../../../theme.dart';

/// 起動ゲートのフェーズ。選択 →（起動時のみ）ヘルス待ち。
enum CodingLlmStartupPhase {
  choose,
  waiting,
}

/// llama／Strata の起動選択とモデル読込待ち。
class CodingLlmStartupScreen extends StatelessWidget {
  const CodingLlmStartupScreen({
    super.key,
    required this.phase,
    required this.status,
    this.remaining,
    this.total,
    this.onStartWithLlm,
    this.onOpenWithoutLlm,
  });

  final CodingLlmStartupPhase phase;
  final String status;

  /// ヘルス待ちの残り。待ちに入る前は null。
  final Duration? remaining;

  /// 待ち開始時の制限時間。プログレスの分母。
  final Duration? total;

  final VoidCallback? onStartWithLlm;
  final VoidCallback? onOpenWithoutLlm;

  @override
  Widget build(BuildContext context) {
    return switch (phase) {
      CodingLlmStartupPhase.choose => _ChoiceBody(
          onStartWithLlm: onStartWithLlm,
          onOpenWithoutLlm: onOpenWithoutLlm,
        ),
      CodingLlmStartupPhase.waiting => _WaitingBody(
          status: status,
          remaining: remaining,
          total: total,
        ),
    };
  }
}

class _ChoiceBody extends StatelessWidget {
  const _ChoiceBody({
    this.onStartWithLlm,
    this.onOpenWithoutLlm,
  });

  final VoidCallback? onStartWithLlm;
  final VoidCallback? onOpenWithoutLlm;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: colors.pageBackground,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'lmcode',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'ローカル LLM を起動しますか？',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.contentForeground,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '編集やターミナルだけ使うときは起動せずに開けます。'
                  'あとからフッターの「LLM起動」でも開始できます。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.contentMuted,
                  ),
                ),
                const SizedBox(height: 36),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onStartWithLlm,
                    child: const Text('ローカルLLMを起動して開く'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onOpenWithoutLlm,
                    child: const Text('起動せずに開く'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaitingBody extends StatelessWidget {
  const _WaitingBody({
    required this.status,
    this.remaining,
    this.total,
  });

  final String status;
  final Duration? remaining;
  final Duration? total;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final seconds = remaining == null ? null : _ceilSeconds(remaining!);
    final progress = _progress(total: total, remaining: remaining);

    return Scaffold(
      backgroundColor: colors.pageBackground,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'lmcode',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 36),
                if (seconds == null)
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: colors.primary,
                    ),
                  )
                else ...[
                  Text(
                    '残り $seconds 秒',
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: colors.contentForeground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: progress,
                      color: colors.primary,
                      backgroundColor: colors.subtleBorder,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.contentForeground,
                  ),
                ),
                if (seconds != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '0 になると起動を打ち切り、アプリを開きます。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.contentMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static int _ceilSeconds(Duration remaining) {
    if (remaining <= Duration.zero) return 0;
    return (remaining.inMilliseconds / 1000).ceil();
  }

  static double? _progress({
    required Duration? total,
    required Duration? remaining,
  }) {
    if (total == null || remaining == null) return null;
    final totalMs = total.inMilliseconds;
    if (totalMs <= 0) return 1;
    final left = remaining.inMilliseconds.clamp(0, totalMs);
    return (1 - left / totalMs).clamp(0.0, 1.0);
  }
}
