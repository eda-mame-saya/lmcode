import 'package:flutter/material.dart';

import '../../../theme.dart';

/// llama／Strata のモデル読込待ち。残り秒数を出して、起動ウィンドウが真っ黒に見えないようにする。
class CodingLlmStartupScreen extends StatelessWidget {
  const CodingLlmStartupScreen({
    super.key,
    required this.status,
    this.remaining,
    this.total,
  });

  final String status;

  /// ヘルス待ちの残り。待ちに入る前は null。
  final Duration? remaining;

  /// 待ち開始時の制限時間。プログレスの分母。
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
