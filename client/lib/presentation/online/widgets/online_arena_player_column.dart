import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/widgets/online_arena_slots.dart';

/// Displays either a player's revealed orb, name, and BP pill or the animated
/// radar placeholder while matchmaking is still searching.
class OnlineArenaPlayerColumn extends StatelessWidget {
  final Widget avatar;
  final String? role;
  final String name;
  final String bpText;
  final Color accent;
  final bool isFirst;
  final bool matched;
  final double nameProgress;

  const OnlineArenaPlayerColumn({
    super.key,
    required this.avatar,
    required this.role,
    required this.name,
    required this.bpText,
    required this.accent,
    required this.isFirst,
    required this.matched,
    this.nameProgress = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        const SizedBox(height: 10),
        ClipRect(
          child: Opacity(
            opacity: matched ? nameProgress.clamp(0.0, 1.0) : 1.0,
            child: Transform.translate(
              offset: Offset(0, matched ? (1.0 - nameProgress) * 16.0 : 0.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (role != null) ...[
                    Text(
                      role!,
                      style: SplodeTextStyles.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.0,
                        color: Colors.white38,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: SplodeTextStyles.outfit(
                      fontSize: matched ? 16 : 14,
                      fontWeight: matched ? FontWeight.w800 : FontWeight.w600,
                      color: matched ? Colors.white : Colors.white70,
                      letterSpacing: matched ? 0.2 : 0.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: matched ? 1.5 : 0,
          width: matched ? 48 * nameProgress.clamp(0.0, 1.0) : 0,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                accent.withValues(alpha: 0.85),
                Colors.transparent,
              ],
            ),
          ),
        ),
        SizedBox(height: matched ? 6 : 2),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: matched ? 9 : 0,
            vertical: matched ? 2.5 : 0,
          ),
          decoration: matched
              ? BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.30),
                    width: 0.8,
                  ),
                )
              : null,
          child: Text(
            bpText,
            style: SplodeTextStyles.inter(
              fontSize: matched ? 11 : 11.5,
              fontWeight: matched ? FontWeight.w700 : FontWeight.w600,
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 7),
        if (isFirst)
          ArenaFirstTag(color: accent)
        else
          const SizedBox(height: 14),
      ],
    );
  }
}

/// Right-hand matchup slot that morphs smoothly from radar sweep to opponent orb.
class OnlineArenaOpponentSlot extends StatelessWidget {
  final bool matched;
  final OnlinePlayer? opponent;
  final Color accent;
  final double wave;
  final int elapsedSeconds;
  final double nameProgress;
  final double bpRollProgress;
  final AnimationController pulseController;
  final AnimationController orbitController;

  const OnlineArenaOpponentSlot({
    super.key,
    required this.matched,
    required this.opponent,
    required this.accent,
    required this.wave,
    required this.elapsedSeconds,
    required this.nameProgress,
    required this.bpRollProgress,
    required this.pulseController,
    required this.orbitController,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.65, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: matched && opponent != null
          ? ArenaOrbAvatar(
              key: const ValueKey('opp_orb'),
              color: opponent!.color,
              pulse: wave,
            )
          : ArenaRadarAvatar(
              key: const ValueKey('opp_radar'),
              pulseController: pulseController,
              orbitController: orbitController,
              color: accent,
            ),
    );

    if (!matched || opponent == null) {
      return OnlineArenaPlayerColumn(
        avatar: avatar,
        role: null,
        name: 'Searching…',
        bpText: searchWindowLabel(elapsedSeconds),
        accent: Colors.white54,
        isFirst: false,
        matched: false,
      );
    }

    final startBp = (opponent!.rating - 80).clamp(0, opponent!.rating);
    final shownBp =
        (startBp + ((opponent!.rating - startBp) * bpRollProgress)).round();

    return OnlineArenaPlayerColumn(
      avatar: avatar,
      role: 'OPPONENT',
      name: opponent!.username,
      bpText: '$shownBp BP',
      accent: opponent!.color,
      isFirst: opponent!.seatIndex == 0,
      matched: true,
      nameProgress: nameProgress,
    );
  }
}

/// Flanked status header morphing between `FINDING MATCH` and `MATCH FOUND`.
class OnlineArenaHeader extends StatelessWidget {
  final bool matched;
  final Color accent;

  const OnlineArenaHeader({
    super.key,
    required this.matched,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      switchInCurve: Curves.easeOutCubic,
      child: Row(
        key: ValueKey(matched ? 'hdr_found' : 'hdr_search'),
        children: [
          Expanded(child: ArenaFadeLine(color: accent, rightToLeft: true)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              matched ? 'MATCH FOUND' : 'FINDING MATCH',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2.6,
                color: matched ? SplodeColors.goldHighlight : Colors.white54,
              ),
            ),
          ),
          Expanded(child: ArenaFadeLine(color: accent, rightToLeft: false)),
        ],
      ),
    );
  }
}
