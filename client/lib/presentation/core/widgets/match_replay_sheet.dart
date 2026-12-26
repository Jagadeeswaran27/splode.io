import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/domain/models/move_record.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/game/widgets/move_mini_grid.dart';

/// Reusable royal match replay bottom sheet featuring mini-grid cell dots,
/// tactical zone labels (`Corner` / `Edge` / `Center`), and `BLAST` badges.
///
/// Shared by local/bot matches and live online multiplayer matches.
class MatchReplaySheet extends StatelessWidget {
  final List<GameState> history;
  final int viewIndex;
  final MatchConfig matchConfig;
  final ValueChanged<int> onSelectIndex;

  const MatchReplaySheet({
    super.key,
    required this.history,
    required this.viewIndex,
    required this.matchConfig,
    required this.onSelectIndex,
  });

  @override
  Widget build(BuildContext context) {
    // Include only entries that carry a move (skipping empty initial state).
    final entries = <({int index, GameState state, MoveRecord move})>[];
    for (int i = 0; i < history.length; i++) {
      final move = history[i].lastMove;
      if (move != null) {
        entries.add((index: i, state: history[i], move: move));
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF131312),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(
            color: SplodeColors.gold.withValues(alpha: 0.28),
            width: 1.2,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'MATCH REPLAY',
                          style: SplodeTextStyles.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.2,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entries.isEmpty
                              ? 'No moves yet'
                              : '${entries.length} ${entries.length == 1 ? 'move' : 'moves'} · Tap any row to inspect',
                          style: SplodeTextStyles.inter(
                            color: Colors.white54,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white54,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              color: Colors.white.withValues(alpha: 0.08),
            ),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        'Play a move to start building replay history.',
                        style: SplodeTextStyles.inter(
                          color: Colors.white38,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, idx) {
                        final entry = entries[idx];
                        final move = entry.move;
                        final player = matchConfig.players.firstWhere(
                          (p) => p.id == move.playerId,
                          orElse: () => matchConfig.players.first,
                        );
                        final isSelected = entry.index == viewIndex;

                        return _ReplayRow(
                          move: move,
                          player: player,
                          rows: matchConfig.rows,
                          cols: matchConfig.cols,
                          isSelected: isSelected,
                          onTap: () {
                            onSelectIndex(entry.index);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplayRow extends StatelessWidget {
  final MoveRecord move;
  final PlayerConfig player;
  final int rows;
  final int cols;
  final bool isSelected;
  final VoidCallback onTap;

  const _ReplayRow({
    required this.move,
    required this.player,
    required this.rows,
    required this.cols,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final zone = move.zoneLabel(rows, cols);

    return Material(
      color: isSelected
          ? player.color.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? player.color.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.06),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              MoveMiniGrid(
                rows: rows,
                cols: cols,
                targetRow: move.row,
                targetCol: move.col,
                color: player.color,
                causedExplosion: move.causedExplosion,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            player.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SplodeTextStyles.outfit(
                              color: isSelected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· Move ${move.turnNumber}',
                          style: SplodeTextStyles.inter(
                            color: Colors.white38,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Placed at ${move.toGridLabel()} · $zone',
                      style: SplodeTextStyles.inter(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (move.causedExplosion)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: SplodeColors.gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: SplodeColors.gold.withValues(alpha: 0.45),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 12,
                        color: SplodeColors.goldHighlight,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'BLAST',
                        style: SplodeTextStyles.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: SplodeColors.goldHighlight,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              if (isSelected) ...[
                const SizedBox(width: 6),
                Icon(Icons.visibility_rounded, color: player.color, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
