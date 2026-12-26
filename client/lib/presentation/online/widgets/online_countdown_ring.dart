import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Glowing circular countdown ring with animated popping numerals (`5 → 1 → GO!`).
class OnlineCountdownRing extends StatelessWidget {
  final AnimationController controller;
  final Duration totalDuration;
  final Color accentColor;

  const OnlineCountdownRing({
    super.key,
    required this.controller,
    required this.totalDuration,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final totalMs = totalDuration.inMilliseconds;
        final remainingFraction = (1.0 - controller.value).clamp(0.0, 1.0);
        final remainingMs = remainingFraction * totalMs;
        final remainingSec = (remainingMs / 1000).ceil();
        final label = remainingSec > 0 ? '$remainingSec' : 'GO!';
        final isFinalStretch = remainingSec <= 2;
        final ringColor =
            isFinalStretch ? SplodeColors.goldHighlight : accentColor;

        return SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: ringColor.withValues(
                        alpha: isFinalStretch ? 0.36 : 0.18,
                      ),
                      blurRadius: isFinalStretch ? 22 : 14,
                    ),
                  ],
                ),
              ),
              CustomPaint(
                size: const Size(68, 68),
                painter: _CountdownRingPainter(
                  progress: remainingFraction,
                  color: ringColor,
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.55, end: 1.0).animate(
                      animation,
                    ),
                    child: child,
                  ),
                ),
                child: Text(
                  label,
                  key: ValueKey(label),
                  style: SplodeTextStyles.outfit(
                    fontSize: remainingSec > 0 ? 28 : 20,
                    fontWeight: FontWeight.w900,
                    color: isFinalStretch
                        ? SplodeColors.goldHighlight
                        : Colors.white,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _CountdownRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    if (progress <= 0) return;

    final sweep = math.pi * 2 * progress;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..color = color,
    );

    final tipAngle = -math.pi / 2 + sweep;
    final tipPos = Offset(
      center.dx + radius * math.cos(tipAngle),
      center.dy + radius * math.sin(tipAngle),
    );
    canvas.drawCircle(
      tipPos,
      3.5,
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(_CountdownRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
