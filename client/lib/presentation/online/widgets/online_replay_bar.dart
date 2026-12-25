import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/game_state.dart';

/// Persistent replay scrubber shown at the bottom of [OnlineMatchScreen],
/// matching local/bot match replay while adding a live-state indicator.
class OnlineReplayBar extends StatelessWidget {
  final GameState viewedState;
  final int viewIndex;
  final int totalEntries;
  final bool isLive;
  final VoidCallback onStart;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onLive;

  const OnlineReplayBar({
    super.key,
    required this.viewedState,
    required this.viewIndex,
    required this.totalEntries,
    required this.isLive,
    required this.onStart,
    required this.onBack,
    required this.onForward,
    required this.onLive,
  });

  @override
  Widget build(BuildContext context) {
    final lastMove = viewedState.lastMove;
    final canGoBack = viewIndex > 0;
    final canGoForward = !isLive && viewIndex < totalEntries - 1;
    final accent = const Color(0xFFD4A44C);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isLive
              ? Colors.white.withValues(alpha: 0.05)
              : accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(
            color: isLive
                ? Colors.white.withValues(alpha: 0.10)
                : accent.withValues(alpha: 0.40),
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
                          : 'Start',
                      style: GoogleFonts.outfit(
                        color: isLive ? Colors.white : const Color(0xFFFFDF7D),
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    if (lastMove != null && lastMove.causedExplosion) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.bolt_rounded,
                        size: 14,
                        color: Color(0xFFFFDF7D),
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
                  color: canGoForward || !isLive
                      ? Colors.white70
                      : Colors.white24,
                ),
                onPressed: canGoForward || !isLive ? onLive : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
