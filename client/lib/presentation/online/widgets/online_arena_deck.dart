import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/widgets/online_countdown_ring.dart';

/// Lower deck of [OnlineMatchArenaCard] morphing between elapsed search timer
/// and the pre-match countdown ring.
class OnlineArenaDeck extends StatelessWidget {
  final bool matched;
  final Color accent;
  final int elapsedSeconds;
  final Duration revealDuration;
  final AnimationController pulseController;
  final AnimationController countdownController;

  const OnlineArenaDeck({
    super.key,
    required this.matched,
    required this.accent,
    required this.elapsedSeconds,
    required this.revealDuration,
    required this.pulseController,
    required this.countdownController,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
            child: child,
          ),
        ),
        child: matched
            ? Column(
                key: const ValueKey('deck_countdown'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  OnlineCountdownRing(
                    controller: countdownController,
                    totalDuration: revealDuration,
                    accentColor: accent,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ENTERING ARENA',
                    style: SplodeTextStyles.outfit(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white38,
                      letterSpacing: 2.4,
                    ),
                  ),
                ],
              )
            : AnimatedBuilder(
                key: const ValueKey('deck_elapsed'),
                animation: pulseController,
                builder: (context, _) {
                  final glow =
                      0.12 + 0.12 * math.sin(pulseController.value * math.pi * 2);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: glow * 0.5),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.25 + glow),
                      ),
                    ),
                    child: Text(
                      formatElapsed(elapsedSeconds),
                      style: SplodeTextStyles.outfit(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1.6,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
