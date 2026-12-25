import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/coding_flow_file.dart';

/// フロー図の図形 5 種の外形を描く [CustomPainter]（基本設計 22 §2.1）。
class CodingFlowShapePainter extends CustomPainter {
  const CodingFlowShapePainter({
    required this.shape,
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
  });

  final CodingFlowShapeKind shape;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;

  static double ioSkew(Size size) => math.min(16.0, size.width * 0.14);

  static double subroutineInset(Size size) =>
      math.min(12.0, size.width * 0.12);

  static EdgeInsets contentPadding(CodingFlowShapeKind shape, Size size) {
    return switch (shape) {
      CodingFlowShapeKind.terminal => EdgeInsets.symmetric(
        horizontal: math.min(18.0, size.height * 0.35),
        vertical: 6,
      ),
      CodingFlowShapeKind.process => const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      CodingFlowShapeKind.decision => EdgeInsets.symmetric(
        horizontal: size.width * 0.22,
        vertical: size.height * 0.22,
      ),
      CodingFlowShapeKind.io => EdgeInsets.symmetric(
        horizontal: ioSkew(size) + 8,
        vertical: 6,
      ),
      CodingFlowShapeKind.subroutine => EdgeInsets.symmetric(
        horizontal: subroutineInset(size) + 8,
        vertical: 6,
      ),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final inset = borderWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0, size.width - borderWidth),
      math.max(0, size.height - borderWidth),
    );
    if (rect.isEmpty) return;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = borderColor
      ..strokeWidth = borderWidth
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    switch (shape) {
      case CodingFlowShapeKind.terminal:
        final radius = Radius.circular(rect.shortestSide / 2);
        final rrect = RRect.fromRectAndRadius(rect, radius);
        canvas
          ..drawRRect(rrect, fillPaint)
          ..drawRRect(rrect, strokePaint);
      case CodingFlowShapeKind.process:
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
        canvas
          ..drawRRect(rrect, fillPaint)
          ..drawRRect(rrect, strokePaint);
      case CodingFlowShapeKind.decision:
        final path = Path()
          ..moveTo(rect.center.dx, rect.top)
          ..lineTo(rect.right, rect.center.dy)
          ..lineTo(rect.center.dx, rect.bottom)
          ..lineTo(rect.left, rect.center.dy)
          ..close();
        canvas
          ..drawPath(path, fillPaint)
          ..drawPath(path, strokePaint);
      case CodingFlowShapeKind.io:
        final skew = ioSkew(rect.size);
        final path = Path()
          ..moveTo(rect.left + skew, rect.top)
          ..lineTo(rect.right, rect.top)
          ..lineTo(rect.right - skew, rect.bottom)
          ..lineTo(rect.left, rect.bottom)
          ..close();
        canvas
          ..drawPath(path, fillPaint)
          ..drawPath(path, strokePaint);
      case CodingFlowShapeKind.subroutine:
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3));
        canvas
          ..drawRRect(rrect, fillPaint)
          ..drawRRect(rrect, strokePaint);
        final barInset = subroutineInset(rect.size);
        if (rect.width > barInset * 2 + 8) {
          canvas
            ..drawLine(
              Offset(rect.left + barInset, rect.top),
              Offset(rect.left + barInset, rect.bottom),
              strokePaint,
            )
            ..drawLine(
              Offset(rect.right - barInset, rect.top),
              Offset(rect.right - barInset, rect.bottom),
              strokePaint,
            );
        }
    }
  }

  @override
  bool shouldRepaint(covariant CodingFlowShapePainter oldDelegate) {
    return oldDelegate.shape != shape ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.borderWidth != borderWidth;
  }
}

/// ツールバー用の小さな図形アイコン。
class CodingFlowShapeMiniIcon extends StatelessWidget {
  const CodingFlowShapeMiniIcon({
    super.key,
    required this.shape,
    this.width = 20,
    this.height = 13,
  });

  final CodingFlowShapeKind shape;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: CodingFlowShapePainter(
          shape: shape,
          fillColor: scheme.surfaceContainerHighest,
          borderColor: scheme.onSurfaceVariant,
          borderWidth: 1.3,
        ),
      ),
    );
  }
}
