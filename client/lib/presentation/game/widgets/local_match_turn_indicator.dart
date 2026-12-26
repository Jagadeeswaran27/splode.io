import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';

/// Animated floating pill displaying the active player or bot thinking state.
class LocalMatchTurnIndicator extends StatelessWidget {
  final PlayerConfig currentPlayerConfig;

  const LocalMatchTurnIndicator({
    super.key,
    required this.currentPlayerConfig,
  });

  @override
  Widget build(BuildContext context) {
    final color = currentPlayerConfig.color;

    return SizedBox(
      height: context.isShortScreen ? 76.0 : 96.0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: color.withValues(alpha: 0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.15),
                blurRadius: 12,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (currentPlayerConfig.isAi)
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.2),
                  ),
                  child: Icon(
                    Icons.smart_toy_rounded,
                    size: 16,
                    color: color,
                  ),
                )
              else
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.6),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 14),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    currentPlayerConfig.isAi
                        ? 'BOT THINKING...'
                        : 'CURRENT TURN',
                    style: SplodeTextStyles.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
                      letterSpacing: 2,
                    ),
                  ),
                  Text(
                    currentPlayerConfig.name,
                    style: SplodeTextStyles.outfit(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
