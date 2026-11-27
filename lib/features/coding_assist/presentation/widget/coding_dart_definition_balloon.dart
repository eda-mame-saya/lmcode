import 'package:flutter/material.dart';

/// エディタ上に出す定義の吹き出し。別ページには遷移しない。
///
/// 本文は全文を出す。内容の高さは画面の空きに合わせ、収まらないときだけスクロールする。
class CodingDartDefinitionBalloon extends StatefulWidget {
  const CodingDartDefinitionBalloon({
    super.key,
    required this.anchor,
    required this.title,
    required this.body,
    required this.onDismiss,
  });

  final Offset anchor;
  final String title;
  final String body;
  final VoidCallback onDismiss;

  @override
  State<CodingDartDefinitionBalloon> createState() =>
      _CodingDartDefinitionBalloonState();
}

class _CodingDartDefinitionBalloonState
    extends State<CodingDartDefinitionBalloon> {
  /// macOS／Windows では SingleChildScrollView が PrimaryScrollController を
  /// 自動で使わないため、Scrollbar と共有する専用コントローラを持つ。
  final ScrollController _scrollController = ScrollController();

  static const double _screenMargin = 8;
  static const double _gap = 12;
  static const double _headerHeight = 40;
  static const double _dividerHeight = 1;
  static const double _bodyPaddingTop = 8;
  static const double _bodyPaddingBottom = 12;
  static const double _bodyPaddingHorizontal = 12;
  static const double _minBalloonHeight = 120;
  static const double _bodyFontSize = 12;
  static const double _bodyLineHeight = 1.35;

  Offset get anchor => widget.anchor;
  String get title => widget.title;
  String get body => widget.body;
  VoidCallback get onDismiss => widget.onDismiss;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 16).clamp(240.0, 560.0).toDouble();

    var left = anchor.dx;
    if (left + width > size.width - _screenMargin) {
      left = size.width - width - _screenMargin;
    }
    if (left < _screenMargin) left = _screenMargin;

    // 下と上のうち空きが大きい側に出す。
    final spaceBelow = size.height - (anchor.dy + _gap) - _screenMargin;
    final spaceAbove = anchor.dy - _gap - _screenMargin;
    final placeBelow = spaceBelow >= spaceAbove;
    final maxBalloonHeight = (placeBelow ? spaceBelow : spaceAbove)
        .clamp(_minBalloonHeight, double.infinity)
        .toDouble();

    final scheme = Theme.of(context).colorScheme;
    final bodyStyle = TextStyle(
      fontSize: _bodyFontSize,
      height: _bodyLineHeight,
      fontFamily: 'monospace',
      color: scheme.onSurface,
    );

    // 本文の実高さ。少なければ縮め、多ければ最大高さで打ち止めてスクロールさせる。
    final painter = TextPainter(
      text: TextSpan(text: body, style: bodyStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(
        maxWidth: width - _bodyPaddingHorizontal * 2,
      );
    final contentHeight =
        painter.height + _bodyPaddingTop + _bodyPaddingBottom;
    final bodyMaxHeight =
        maxBalloonHeight - _headerHeight - _dividerHeight;
    final bodyHeight = contentHeight < bodyMaxHeight
        ? contentHeight
        : bodyMaxHeight;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onDismiss,
            onSecondaryTap: onDismiss,
          ),
        ),
        Positioned(
          left: left,
          top: placeBelow ? anchor.dy + _gap : null,
          bottom: placeBelow ? null : size.height - (anchor.dy - _gap),
          width: width,
          child: GestureDetector(
            onTap: () {},
            child: Material(
              elevation: 8,
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxBalloonHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: _headerHeight,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12, right: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '閉じる',
                              visualDensity: VisualDensity.compact,
                              onPressed: onDismiss,
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: _dividerHeight),
                    Flexible(
                      child: SizedBox(
                        height: bodyHeight,
                        child: Scrollbar(
                          controller: _scrollController,
                          thumbVisibility: contentHeight > bodyMaxHeight,
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(
                              _bodyPaddingHorizontal,
                              _bodyPaddingTop,
                              _bodyPaddingHorizontal,
                              _bodyPaddingBottom,
                            ),
                            child: SelectableText(body, style: bodyStyle),
                          ),
                        ),
                      ),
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
