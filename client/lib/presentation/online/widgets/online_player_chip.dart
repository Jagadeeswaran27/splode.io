import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/models/online_match_models.dart';

/// Shared player card displaying orb color, username, active glow, and BP/`OUT` status.
class OnlinePlayerChip extends StatelessWidget {
  final OnlinePlayer player;
  final bool isActive;
  final bool isEliminated;
  final bool isMe;

  const OnlinePlayerChip({
    super.key,
    required this.player,
    required this.isActive,
    required this.isEliminated,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveActive = isActive && !isEliminated;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: effectiveActive
            ? player.color.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: isEliminated ? 0.02 : 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: effectiveActive
              ? player.color.withValues(alpha: 0.75)
              : Colors.white.withValues(alpha: isEliminated ? 0.04 : 0.08),
          width: effectiveActive ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isEliminated
                  ? player.color.withValues(alpha: 0.3)
                  : player.color,
              boxShadow: effectiveActive
                  ? [
                      BoxShadow(
                        color: player.color.withValues(alpha: 0.65),
                        blurRadius: 8,
                      ),
                    ]
                  : const [],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isMe ? '${player.username} (You)' : player.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 13,
                    fontWeight:
                        effectiveActive ? FontWeight.w800 : FontWeight.w600,
                    color: isEliminated ? Colors.white38 : Colors.white,
                  ),
                ),
                Text(
                  isEliminated ? 'OUT' : '${player.rating} BP',
                  style: SplodeTextStyles.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isEliminated ? SplodeColors.danger : Colors.white54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
