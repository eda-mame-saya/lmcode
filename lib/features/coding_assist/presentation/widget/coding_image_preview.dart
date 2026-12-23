import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../theme.dart';

/// ツリーから開いた png / jpeg / jpg の読み取り専用プレビュー。
class CodingImagePreviewPane extends StatefulWidget {
  const CodingImagePreviewPane({
    super.key,
    required this.absolutePath,
    required this.cacheEpoch,
  });

  final String absolutePath;
  final int cacheEpoch;

  @override
  State<CodingImagePreviewPane> createState() => _CodingImagePreviewPaneState();
}

class _CodingImagePreviewPaneState extends State<CodingImagePreviewPane> {
  @override
  void didUpdateWidget(covariant CodingImagePreviewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheEpoch != widget.cacheEpoch ||
        oldWidget.absolutePath != widget.absolutePath) {
      FileImage(File(oldWidget.absolutePath)).evict();
    }
  }

  @override
  Widget build(BuildContext context) {
    final absolutePath = widget.absolutePath;
    final cacheEpoch = widget.cacheEpoch;
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final file = File(absolutePath);

    return ColoredBox(
      color: colors.previewBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'ビュー（編集不可）· 画像',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              minScale: 0.1,
              maxScale: 8,
              child: Center(
                child: Image.file(
                  file,
                  key: ValueKey('$absolutePath-$cacheEpoch'),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '画像を表示できません: $absolutePath',
                        style: TextStyle(color: scheme.error),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
