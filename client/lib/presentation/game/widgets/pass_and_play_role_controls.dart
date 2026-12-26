import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/presentation/game/models/offline_lobby_player.dart';

/// Color swatch circle supporting seamless tap-to-swap feedback.
class PassAndPlayColorSwatch extends StatelessWidget {
  final Color color;
  final bool isSelected;
  final bool isUsedByOther;
  final VoidCallback onTap;

  const PassAndPlayColorSwatch({
    super.key,
    required this.color,
    required this.isSelected,
    required this.isUsedByOther,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Tooltip(
        message: isUsedByOther ? 'Swap color' : 'Select color',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 26,
          height: 26,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected
                  ? Colors.white
                  : (isUsedByOther
                        ? Colors.white.withValues(alpha: 0.36)
                        : Colors.transparent),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.65),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isUsedByOther && !isSelected
                  ? color.withValues(alpha: 0.68)
                  : color,
            ),
            child: isUsedByOther && !isSelected
                ? const Center(
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 12,
                      color: Colors.black87,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Locked `HUMAN` badge shown on Seat 1 (host).
class PassAndPlayHostBadge extends StatelessWidget {
  final Color accent;

  const PassAndPlayHostBadge({super.key, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_rounded, size: 13.5, color: accent),
          const SizedBox(width: 5),
          Text(
            'HUMAN',
            style: SplodeTextStyles.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.85),
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

/// Role selector dropdown allowing `Human`, `Easy Bot`, or `Medium Bot`
/// while enforcing the session's 1-bot cap.
class PassAndPlayRoleSelector extends StatelessWidget {
  final OfflineLobbySeat seat;
  final bool botLimitReached;
  final ValueChanged<AiDifficulty?> onSelectRole;

  const PassAndPlayRoleSelector({
    super.key,
    required this.seat,
    required this.botLimitReached,
    required this.onSelectRole,
  });

  String get _label {
    if (!seat.isAi) return 'HUMAN';
    return seat.aiDifficulty == AiDifficulty.easy ? 'EASY BOT' : 'MED BOT';
  }

  @override
  Widget build(BuildContext context) {
    final botsDisabled = botLimitReached && !seat.isAi;
    final accent = seat.color;

    return PopupMenuButton<String>(
      color: SplodeColors.dialogBackground,
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      onSelected: (value) {
        if (value == 'human') {
          onSelectRole(null);
        } else {
          final diff = kPassAndPlayBotDifficulties.firstWhere(
            (d) => d.name == value,
          );
          onSelectRole(diff);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'human',
          child: Row(
            children: [
              const Icon(Icons.person_rounded, size: 16, color: Colors.white70),
              const SizedBox(width: 10),
              Text(
                'Human',
                style: SplodeTextStyles.inter(
                  color: !seat.isAi ? SplodeColors.goldHighlight : Colors.white,
                  fontWeight: !seat.isAi ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        ...kPassAndPlayBotDifficulties.map((diff) {
          final isCurrent = seat.isAi && seat.aiDifficulty == diff;
          final label = diff == AiDifficulty.easy ? 'Easy Bot' : 'Medium Bot';
          return PopupMenuItem(
            value: diff.name,
            enabled: !botsDisabled,
            child: Row(
              children: [
                Icon(
                  Icons.smart_toy_rounded,
                  size: 16,
                  color: isCurrent
                      ? SplodeColors.goldHighlight
                      : (botsDisabled ? Colors.white24 : Colors.white54),
                ),
                const SizedBox(width: 10),
                Text(
                  botsDisabled ? '$label (1 max)' : label,
                  style: SplodeTextStyles.inter(
                    color: isCurrent
                        ? SplodeColors.goldHighlight
                        : (botsDisabled ? Colors.white30 : Colors.white70),
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: seat.isAi
              ? accent.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: seat.isAi
                ? accent.withValues(alpha: 0.58)
                : Colors.white.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              seat.isAi ? Icons.smart_toy_rounded : Icons.person_rounded,
              size: 13.5,
              color: seat.isAi ? accent : Colors.white.withValues(alpha: 0.9),
            ),
            const SizedBox(width: 5),
            Text(
              _label,
              style: SplodeTextStyles.outfit(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: seat.isAi ? accent : Colors.white.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: seat.isAi ? accent : Colors.white70,
            ),
          ],
        ),
      ),
    );
  }
}
