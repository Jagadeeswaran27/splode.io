import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/splode_avatar.dart';

/// Soft ambient corner spotlight tinted in a player's assigned color.
class ArenaSpotlightGlow extends StatelessWidget {
  final Color color;
  final double opacity;

  const ArenaSpotlightGlow({
    super.key,
    required this.color,
    this.opacity = 0.14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      height: 160,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: opacity * 0.35),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.48, 1.0],
        ),
      ),
    );
  }
}

/// Fading horizontal hairline divider used in headers and section breaks.
class ArenaFadeLine extends StatelessWidget {
  final Color color;
  final bool rightToLeft;

  const ArenaFadeLine({
    super.key,
    required this.color,
    this.rightToLeft = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: rightToLeft
              ? [Colors.transparent, color.withValues(alpha: 0.45)]
              : [color.withValues(alpha: 0.45), Colors.transparent],
        ),
      ),
    );
  }
}

/// Layered precision orb emblem matching Splode's in-game orbs.
class ArenaOrbAvatar extends StatelessWidget {
  final Color color;
  final double pulse;
  final bool showPersonIcon;
  final String? avatarUrl;

  const ArenaOrbAvatar({
    super.key,
    required this.color,
    required this.pulse,
    this.showPersonIcon = false,
    this.avatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 78,
      child: Center(
        child: Container(
          width: 72,
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: 0.24 + pulse * 0.16),
              width: 1.0,
            ),
          ),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  color.withValues(alpha: 0.30 + pulse * 0.10),
                  color.withValues(alpha: 0.08),
                ],
              ),
              border: Border.all(
                color: color.withValues(alpha: 0.80),
                width: 1.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.22 + pulse * 0.18),
                  blurRadius: 16 + pulse * 6,
                ),
              ],
            ),
            child: Center(
              child: showPersonIcon
                  ? ((avatarUrl?.trim().isNotEmpty ?? false)
                        ? SplodeAvatar(
                            avatarUrl: avatarUrl,
                            radius: 27,
                            accentColor: color,
                            borderWidth: 0,
                          )
                        : Icon(Icons.person_rounded, color: color, size: 26))
                  : Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.32, -0.32),
                          radius: 0.85,
                          colors: [
                            Colors.white.withValues(alpha: 0.85),
                            color,
                            color.withValues(alpha: 0.72),
                          ],
                          stops: const [0.0, 0.38, 1.0],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.70),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Spinning orbital radar scanner with dual sonar ripples shown while searching.
class ArenaRadarAvatar extends StatelessWidget {
  final AnimationController pulseController;
  final AnimationController orbitController;
  final Color color;

  const ArenaRadarAvatar({
    super.key,
    required this.pulseController,
    required this.orbitController,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 78,
      child: AnimatedBuilder(
        animation: Listenable.merge([pulseController, orbitController]),
        builder: (context, child) {
          final p1 = pulseController.value;
          final p2 = (p1 + 0.5) % 1.0;

          return Stack(
            alignment: Alignment.center,
            children: [
              _SonarRing(progress: p1, color: color),
              _SonarRing(progress: p2, color: color),
              CustomPaint(
                size: const Size(72, 72),
                painter: _OrbitalScannerPainter(
                  angle: orbitController.value * math.pi * 2,
                  color: color,
                ),
              ),
              child!,
            ],
          );
        },
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.05),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
              width: 1.4,
            ),
          ),
          child: const Icon(
            Icons.person_search_rounded,
            color: Colors.white70,
            size: 24,
          ),
        ),
      ),
    );
  }
}

/// Center radial VS medallion shared by searching and match-found states.
class ArenaVsCrest extends StatelessWidget {
  final Color accent;
  final double pulse;
  final bool isMatched;

  const ArenaVsCrest({
    super.key,
    required this.accent,
    required this.pulse,
    required this.isMatched,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: isMatched ? 38 : 34,
      height: isMatched ? 38 : 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            accent.withValues(
              alpha: (isMatched ? 0.22 : 0.10) + pulse * 0.08,
            ),
            Colors.black.withValues(alpha: 0.35),
          ],
        ),
        border: Border.all(
          color: accent.withValues(
            alpha: (isMatched ? 0.48 : 0.24) + pulse * 0.26,
          ),
          width: isMatched ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(
              alpha: (isMatched ? 0.16 : 0.06) + pulse * 0.16,
            ),
            blurRadius: isMatched ? 16 : 10,
          ),
        ],
      ),
      child: Text(
        'VS',
        style: SplodeTextStyles.outfit(
          fontSize: isMatched ? 11.5 : 11,
          fontWeight: FontWeight.w900,
          color: isMatched ? SplodeColors.goldHighlight : Colors.white70,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

/// Compact indicator denoting the player assigned seat 0 (first move).
class ArenaFirstTag extends StatelessWidget {
  final Color color;

  const ArenaFirstTag({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.7),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            'MOVES FIRST',
            style: SplodeTextStyles.outfit(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

class _SonarRing extends StatelessWidget {
  final double progress;
  final Color color;

  const _SonarRing({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final size = 54.0 + (progress * 26.0);
    final alpha = (1.0 - progress) * 0.45;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: alpha),
          width: 1.4,
        ),
      ),
    );
  }
}

class _OrbitalScannerPainter extends CustomPainter {
  final double angle;
  final Color color;

  _OrbitalScannerPainter({required this.angle, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.08),
    );

    canvas.drawArc(
      rect,
      angle,
      math.pi * 0.75,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: math.pi * 2,
          colors: [
            color.withValues(alpha: 0.0),
            color.withValues(alpha: 0.85),
            Colors.white.withValues(alpha: 0.9),
          ],
          stops: const [0.0, 0.72, 1.0],
          transform: GradientRotation(angle),
        ).createShader(rect),
    );

    canvas.drawArc(
      rect,
      angle + math.pi,
      math.pi * 0.32,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.38),
    );

    final dotAngle = angle + math.pi * 0.75;
    final dotPos = Offset(
      center.dx + radius * math.cos(dotAngle),
      center.dy + radius * math.sin(dotAngle),
    );
    canvas.drawCircle(dotPos, 3.0, Paint()..color = SplodeColors.goldHighlight);
  }

  @override
  bool shouldRepaint(_OrbitalScannerPainter oldDelegate) =>
      oldDelegate.angle != angle || oldDelegate.color != color;
}
