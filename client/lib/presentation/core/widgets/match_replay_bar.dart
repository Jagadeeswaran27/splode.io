import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/game_state.dart';

/// Shared replay scrubber bar used by local/bot matches, live online matches,
/// and archived online match replays.
class MatchReplayBar extends StatelessWidget {
  final GameState viewedState;
  final int viewIndex;
  final int totalEntries;
  final bool isAtLatest;
  final VoidCallback onStart;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onLatest;
  final EdgeInsetsGeometry padding;

  const MatchReplayBar({
    super.key,
    required this.viewedState,
    required this.viewIndex,
    required this.totalEntries,
    required this.isAtLatest,
    required this.onStart,
    required this.onBack,
    required this.onForward,
    required this.onLatest,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 12),
  });

  @override
  Widget build(BuildContext context) {
    final lastMove = viewedState.lastMove;
    final canGoBack = viewIndex > 0;
    final canGoForward = !isAtLatest && viewIndex < totalEntries - 1;
    final canJumpLatest = canGoForward || !isAtLatest;

    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isAtLatest
              ? Colors.white.withValues(alpha: 0.05)
              : SplodeColors.gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(
            color: isAtLatest
                ? Colors.white.withValues(alpha: 0.10)
                : SplodeColors.gold.withValues(alpha: 0.40),
            width: 1.2,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  Icons.skip_previous_rounded,
                  color: canGoBack ? Colors.white70 : Colors.white24,
                ),
                onPressed: canGoBack ? onStart : null,
              ),
              IconButton(
                icon: Icon(
                  Icons.navigate_before_rounded,
                  color: canGoBack ? Colors.white : Colors.white24,
                ),
                onPressed: canGoBack ? onBack : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      lastMove != null
                          ? 'Move ${lastMove.turnNumber} · ${lastMove.toGridLabel()}'
                          : (viewIndex > 0 ? 'Player out' : 'Start'),
                      style: SplodeTextStyles.outfit(
                        color: isAtLatest
                            ? Colors.white
                            : SplodeColors.goldHighlight,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    if (lastMove != null && lastMove.causedExplosion) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.bolt_rounded,
                        size: 14,
                        color: SplodeColors.goldHighlight,
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.navigate_next_rounded,
                  color: canGoForward ? Colors.white : Colors.white24,
                ),
                onPressed: canGoForward ? onForward : null,
              ),
              IconButton(
                icon: Icon(
                  Icons.skip_next_rounded,
                  color: canJumpLatest ? Colors.white70 : Colors.white24,
                ),
                onPressed: canJumpLatest ? onLatest : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
