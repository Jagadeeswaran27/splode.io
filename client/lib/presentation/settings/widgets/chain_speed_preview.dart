import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Compact one-shot 3-node chain reaction preview that fires whenever [speed]
/// changes or the user taps it to replay.
class ChainSpeedPreview extends StatefulWidget {
  final ChainAnimationSpeed speed;

  const ChainSpeedPreview({super.key, required this.speed});

  @override
  State<ChainSpeedPreview> createState() => _ChainSpeedPreviewState();
}

class _ChainSpeedPreviewState extends State<ChainSpeedPreview>
    with SingleTickerProviderStateMixin {
  static const int _baseTotalMs = 1000;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationFor(widget.speed),
    );
  }

  Duration _durationFor(ChainAnimationSpeed speed) {
    final ms = (_baseTotalMs * speed.multiplier).round();
    return Duration(milliseconds: ms < 1 ? 1 : ms);
  }

  @override
  void didUpdateWidget(ChainSpeedPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speed != widget.speed) {
      _play();
    }
  }

  void _play() {
    _controller
      ..stop()
      ..duration = _durationFor(widget.speed)
      ..forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Replay ${widget.speed.label} chain speed preview',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          SplodeHaptics.selectionClick();
          _play();
        },
        child: Container(
          height: 54,
          width: double.infinity,
          decoration: BoxDecoration(
            color: SplodeColors.boardSurface.withValues(alpha: 0.52),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.07),
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _ChainPreviewPainter(progress: _controller.value),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChainPreviewPainter extends CustomPainter {
  final double progress;

  const _ChainPreviewPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height * 0.54;
    final horizontalPad = math.min(42.0, size.width * 0.16);
    final nodeXs = [
      horizontalPad,
      size.width / 2,
      size.width - horizontalPad,
    ];

    // Subtle recessed connector lines between nodes.
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(nodeXs[0], centerY),
      Offset(nodeXs[2], centerY),
      trackPaint,
    );

    // Draw subtle cell sockets.
    for (final x in nodeXs) {
      final socketCenter = Offset(x, centerY);
      canvas.drawCircle(
        socketCenter,
        11.5,
        Paint()..color = Colors.white.withValues(alpha: 0.03),
      );
      canvas.drawCircle(
        socketCenter,
        11.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.09),
      );
    }

    // Idle state: serene resting orb on the first node.
    if (progress <= 0.0 || progress >= 1.0) {
      _drawOrb(canvas, Offset(nodeXs[0], centerY), 7.2, glowOpacity: 0.48);
      _drawOrb(canvas, Offset(nodeXs[1], centerY), 5.0, glowOpacity: 0.14);
      _drawOrb(canvas, Offset(nodeXs[2], centerY), 5.0, glowOpacity: 0.14);
      return;
    }

    // Wave 1: Node 0 charges (0.00-0.10), explodes & flies to Node 1 (0.10-0.45).
    if (progress < 0.10) {
      final t = progress / 0.10;
      _drawOrb(
        canvas,
        Offset(nodeXs[0], centerY),
        7.2 + 2.4 * t,
        glowOpacity: 0.50 + 0.40 * t,
      );
      _drawOrb(canvas, Offset(nodeXs[1], centerY), 5.0, glowOpacity: 0.14);
      _drawOrb(canvas, Offset(nodeXs[2], centerY), 5.0, glowOpacity: 0.14);
      return;
    }

    if (progress < 0.45) {
      final t = (progress - 0.10) / 0.35;
      _drawBurstRing(canvas, Offset(nodeXs[0], centerY), t);
      _drawArcingOrb(canvas, nodeXs[0], nodeXs[1], centerY, t);
      _drawOrb(canvas, Offset(nodeXs[1], centerY), 5.0, glowOpacity: 0.14);
      _drawOrb(canvas, Offset(nodeXs[2], centerY), 5.0, glowOpacity: 0.14);
      return;
    }

    // Wave 2 anticipation on Node 1 (0.45-0.55).
    if (progress < 0.55) {
      final t = (progress - 0.45) / 0.10;
      _drawOrb(
        canvas,
        Offset(nodeXs[1], centerY),
        7.4 + 2.4 * t,
        glowOpacity: 0.55 + 0.40 * t,
      );
      _drawOrb(canvas, Offset(nodeXs[2], centerY), 5.0, glowOpacity: 0.14);
      return;
    }

    // Wave 2 burst & arc from Node 1 to Node 2 (0.55-0.90).
    if (progress < 0.90) {
      final t = (progress - 0.55) / 0.35;
      _drawBurstRing(canvas, Offset(nodeXs[1], centerY), t);
      _drawArcingOrb(canvas, nodeXs[1], nodeXs[2], centerY, t);
      _drawOrb(canvas, Offset(nodeXs[2], centerY), 5.0, glowOpacity: 0.14);
      return;
    }

    // Final settle pulse on Node 2 (0.90-1.00).
    final t = (progress - 0.90) / 0.10;
    _drawBurstRing(canvas, Offset(nodeXs[2], centerY), t * 0.65);
    _drawOrb(
      canvas,
      Offset(nodeXs[2], centerY),
      8.8 - 1.6 * t,
      glowOpacity: 0.90 - 0.40 * t,
    );
  }

  void _drawArcingOrb(
    Canvas canvas,
    double startX,
    double endX,
    double baseY,
    double t,
  ) {
    final eased = Curves.easeInOutCubic.transform(t);
    final x = startX + (endX - startX) * eased;
    final lift = math.sin(eased * math.pi) * 18.0;
    final radius = 6.5 + math.sin(eased * math.pi) * 2.0;
    _drawOrb(canvas, Offset(x, baseY - lift), radius, glowOpacity: 0.78);
  }

  void _drawBurstRing(Canvas canvas, Offset center, double t) {
    final eased = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
    final radius = 8.0 + eased * 18.0;
    final alpha = (1.0 - eased) * 0.72;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1.0 - eased * 0.65)
        ..color = SplodeColors.goldHighlight.withValues(alpha: alpha),
    );
  }

  void _drawOrb(
    Canvas canvas,
    Offset center,
    double radius, {
    required double glowOpacity,
  }) {
    if (glowOpacity > 0.2) {
      canvas.drawCircle(
        center,
        radius * 1.45,
        Paint()
          ..color = SplodeColors.gold.withValues(alpha: glowOpacity * 0.34)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }

    final shader = RadialGradient(
      center: const Alignment(-0.32, -0.35),
      radius: 0.92,
      colors: [
        Colors.white.withValues(alpha: glowOpacity > 0.2 ? 0.96 : 0.35),
        SplodeColors.goldHighlight.withValues(alpha: glowOpacity),
        SplodeColors.gold.withValues(alpha: glowOpacity * 0.9),
      ],
    ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_ChainPreviewPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
