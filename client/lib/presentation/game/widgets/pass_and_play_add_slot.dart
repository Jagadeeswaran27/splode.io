import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Full-width slot button for adding a 3rd or 4th player in Pass & Play.
class PassAndPlayAddSlot extends StatelessWidget {
  final bool enabled;
  final int currentCount;
  final int maxCount;
  final VoidCallback onTap;

  const PassAndPlayAddSlot({
    super.key,
    required this.enabled,
    required this.currentCount,
    required this.maxCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const accent = SplodeColors.gold;

    return Material(
      color: enabled
          ? SplodeColors.surfaceSubtle
          : Colors.white.withValues(alpha: 0.025),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: accent.withValues(alpha: 0.14),
        highlightColor: accent.withValues(alpha: 0.08),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: enabled
                  ? accent.withValues(alpha: 0.42)
                  : Colors.white.withValues(alpha: 0.10),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: enabled
                      ? accent.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: enabled ? SplodeColors.goldHighlight : Colors.white38,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  enabled ? 'Add Player' : 'Small grid supports up to 2 players',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: enabled ? 15 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: enabled ? Colors.white.withValues(alpha: 0.9) : Colors.white54,
                  ),
                ),
              ),
              Text(
                '$currentCount / $maxCount',
                style: SplodeTextStyles.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white54,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
