import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/online_player_chip.dart';

/// Opens a floating 2×2 player roster popover near the top of the match screen
/// so players can inspect everyone's turn glow, BP, and `OUT` status without
/// shrinking or jumping the game board.
Future<void> showOnlinePlayersPopover(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close player list',
    barrierColor: Colors.black.withValues(alpha: 0.48),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => const _OnlinePlayersPopover(),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.06),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _OnlinePlayersPopover extends ConsumerWidget {
  const _OnlinePlayersPopover();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchState = ref.watch(onlineMatchProvider);
    final snapshot = matchState.snapshot;
    if (snapshot == null) return const SizedBox.shrink();

    final players = snapshot.players;
    final visualState = matchState.displayState ?? snapshot.state;
    final activeId = visualState.currentPlayer;
    final isOver = visualState.isGameOver;
    final aliveCount = players
        .where((p) => !visualState.isEliminated(p.userId))
        .length;

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, kToolbarHeight + 8, 16, 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: SplodeColors.dialogBackground.withValues(alpha: 0.97),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: SplodeColors.gold.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'PLAYERS',
                          style: SplodeTextStyles.outfit(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: SplodeColors.gold,
                            letterSpacing: 2.2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$aliveCount/${players.length} ALIVE',
                          style: SplodeTextStyles.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white54,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Colors.white54,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (int i = 0; i < 2 && i < players.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: OnlinePlayerChip(
                              player: players[i],
                              isActive:
                                  players[i].userId == activeId && !isOver,
                              isEliminated:
                                  visualState.isEliminated(players[i].userId),
                              isMe: players[i].userId == matchState.myUserId,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (players.length > 2) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (int i = 2; i < players.length; i++) ...[
                            if (i > 2) const SizedBox(width: 8),
                            Expanded(
                              child: OnlinePlayerChip(
                                player: players[i],
                                isActive:
                                    players[i].userId == activeId && !isOver,
                                isEliminated: visualState
                                    .isEliminated(players[i].userId),
                                isMe: players[i].userId == matchState.myUserId,
                              ),
                            ),
                          ],
                          if (players.length == 3) const Spacer(),
                        ],
                      ),
                    ],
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
