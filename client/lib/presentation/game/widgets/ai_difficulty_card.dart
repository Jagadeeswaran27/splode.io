import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/bot_bp_rules.dart';
import 'package:client/presentation/game/models/ai_difficulty_data.dart';

/// Frosted glass carousel card representing a selectable AI opponent.
class AiDifficultyCard extends StatelessWidget {
  final AiDifficulty difficulty;
  final double interpolation;
  final VoidCallback onTap;

  const AiDifficultyCard({
    super.key,
    required this.difficulty,
    required this.interpolation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final data = kAiDifficulties[difficulty]!;
    final winBp = calculateBotBpDelta(
      difficulty: difficulty.name,
      result: 'win',
      isRanked: true,
    );

    final bgColor = Color.lerp(
      Colors.white.withValues(alpha: 0.03),
      data.color.withValues(alpha: 0.12),
      interpolation,
    )!;
    final borderColor = Color.lerp(
      Colors.white.withValues(alpha: 0.08),
      data.color.withValues(alpha: 0.5),
      interpolation,
    )!;
    final borderWidth = lerpDouble(1.0, 2.0, interpolation)!;
    final shadowColor = Color.lerp(
      Colors.transparent,
      data.color.withValues(alpha: 0.2),
      interpolation,
    )!;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: [
            BoxShadow(color: shadowColor, blurRadius: 40, spreadRadius: -10),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 20.0,
                vertical: 16.0,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 280,
                  height: 400,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (i) {
                          final isFilled = i < data.dangerLevel;
                          final dotColor = isFilled
                              ? Color.lerp(
                                  Colors.white38,
                                  data.color,
                                  interpolation,
                                )
                              : Colors.white.withValues(alpha: 0.1);
                          final dotShadow = isFilled
                              ? Color.lerp(
                                  Colors.transparent,
                                  data.color,
                                  interpolation,
                                )
                              : Colors.transparent;
                          return Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dotColor,
                              boxShadow: [
                                BoxShadow(color: dotShadow!, blurRadius: 8),
                              ],
                            ),
                          );
                        }),
                      ),
                      const Spacer(),
                      Transform.scale(
                        scale: lerpDouble(0.8, 1.0, interpolation)!,
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: data.color.withValues(alpha: 0.1),
                            border: Border.all(
                              color: data.color.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Icon(
                            Icons.smart_toy_rounded,
                            size: 64,
                            color: Color.lerp(
                              Colors.white54,
                              data.color,
                              interpolation,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        data.botName.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: SplodeTextStyles.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color.lerp(
                            Colors.white60,
                            data.color,
                            interpolation,
                          ),
                          letterSpacing: 4,
                        ),
                      ),
                      const Spacer(),
                      if (winBp > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: data.color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: data.color.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.emoji_events_rounded,
                                color: SplodeColors.gold,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'UP TO +$winBp BP',
                                style: SplodeTextStyles.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        data.label,
                        style: SplodeTextStyles.outfit(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        data.subtitle,
                        textAlign: TextAlign.center,
                        style: SplodeTextStyles.inter(
                          fontSize: 12,
                          color: Colors.white70,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
