import 'package:material_ui/material_ui.dart';

/// Compact mini-board indicator highlighting where a move was placed.
///
/// Designed to be stateless and reusable across bot match replay and future
/// online multiplayer match history views.
class MoveMiniGrid extends StatelessWidget {
  final int rows;
  final int cols;
  final int targetRow;
  final int targetCol;
  final Color color;
  final bool causedExplosion;
  final double height;

  const MoveMiniGrid({
    super.key,
    required this.rows,
    required this.cols,
    required this.targetRow,
    required this.targetCol,
    required this.color,
    this.causedExplosion = false,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final aspect = cols / rows;
    final width = (height * aspect).clamp(26.0, 44.0);

    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: causedExplosion
              ? color.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: CustomPaint(
        painter: _MiniGridPainter(
          rows: rows,
          cols: cols,
          targetRow: targetRow,
          targetCol: targetCol,
          color: color,
          causedExplosion: causedExplosion,
        ),
      ),
    );
  }
}

class _MiniGridPainter extends CustomPainter {
  final int rows;
  final int cols;
  final int targetRow;
  final int targetCol;
  final Color color;
  final bool causedExplosion;

  _MiniGridPainter({
    required this.rows,
    required this.cols,
    required this.targetRow,
    required this.targetCol,
    required this.color,
    required this.causedExplosion,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final baseDot = Paint()..color = Colors.white.withValues(alpha: 0.12);

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final cx = (c + 0.5) * cellW;
        final cy = (r + 0.5) * cellH;
        if (r == targetRow && c == targetCol) continue;
        canvas.drawCircle(Offset(cx, cy), 0.9, baseDot);
      }
    }

    if (targetRow >= 0 &&
        targetRow < rows &&
        targetCol >= 0 &&
        targetCol < cols) {
      final center = Offset(
        (targetCol + 0.5) * cellW,
        (targetRow + 0.5) * cellH,
      );
      final dotRadius = (cellW < cellH ? cellW : cellH) * 0.58;

      // Soft outer halo (stronger when move triggered an explosion).
      canvas.drawCircle(
        center,
        dotRadius * (causedExplosion ? 2.1 : 1.55),
        Paint()..color = color.withValues(alpha: causedExplosion ? 0.32 : 0.20),
      );
      if (causedExplosion) {
        canvas.drawCircle(
          center,
          dotRadius * 1.65,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = color.withValues(alpha: 0.70),
        );
      }
      canvas.drawCircle(center, dotRadius, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_MiniGridPainter oldDelegate) =>
      oldDelegate.rows != rows ||
      oldDelegate.cols != cols ||
      oldDelegate.targetRow != targetRow ||
      oldDelegate.targetCol != targetCol ||
      oldDelegate.color != color ||
      oldDelegate.causedExplosion != causedExplosion;
}
