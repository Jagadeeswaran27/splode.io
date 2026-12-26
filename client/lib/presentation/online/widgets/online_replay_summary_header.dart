import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/core/utils/online_history_player_color.dart';

/// Compact summary header shown above the board in [OnlineMatchReplayScreen].
class OnlineReplaySummaryHeader extends StatelessWidget {
  final OnlineHistoryMatch match;
  final String? currentUserId;

  const OnlineReplaySummaryHeader({
    super.key,
    required this.match,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    final result = match.resultFor(currentUserId);
    final isWin = result == 'win';
    final isDraw = result == 'draw';
    final outcomeLabel = isWin ? 'VICTORY' : (isDraw ? 'DRAW' : 'DEFEAT');
    final outcomeColor = isWin
        ? SplodeColors.gold
        : (isDraw ? Colors.white60 : Colors.redAccent.withValues(alpha: 0.9));

    final playerA = match.players.isNotEmpty ? match.players[0] : null;
    final playerB = match.players.length > 1 ? match.players[1] : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: SplodeColors.gold.withValues(alpha: 0.22),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: _PlayerPill(
                player: playerA,
                isWinner: playerA != null && match.winnerId == playerA.userId,
                isRanked: match.isRanked,
                alignEnd: false,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: outcomeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: outcomeColor.withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      outcomeLabel,
                      style: SplodeTextStyles.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: outcomeColor,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    match.endReasonLabel,
                    style: SplodeTextStyles.inter(
                      fontSize: 10,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _PlayerPill(
                player: playerB,
                isWinner: playerB != null && match.winnerId == playerB.userId,
                isRanked: match.isRanked,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerPill extends StatelessWidget {
  final OnlineHistoryPlayer? player;
  final bool isWinner;
  final bool isRanked;
  final bool alignEnd;

  const _PlayerPill({
    required this.player,
    required this.isWinner,
    required this.isRanked,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    if (player == null) return const SizedBox.shrink();

    final ratingText = isRanked && player!.ratingAfter != null
        ? '${player!.ratingBefore} → ${player!.ratingAfter}'
        : '${player!.ratingBefore} BP';

    final nameWidget = Flexible(
      child: Text(
        player!.username,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: SplodeTextStyles.outfit(
          fontSize: 13,
          fontWeight: isWinner ? FontWeight.w800 : FontWeight.w600,
          color: isWinner ? SplodeColors.goldHighlight : Colors.white,
        ),
      ),
    );

    final dotWidget = Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: player!.color,
        shape: BoxShape.circle,
        boxShadow: isWinner
            ? [
                BoxShadow(
                  color: player!.color.withValues(alpha: 0.6),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
    );

    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment:
              alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: alignEnd
              ? [nameWidget, const SizedBox(width: 6), dotWidget]
              : [dotWidget, const SizedBox(width: 6), nameWidget],
        ),
        const SizedBox(height: 2),
        Text(
          ratingText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SplodeTextStyles.inter(fontSize: 10.5, color: Colors.white54),
        ),
      ],
    );
  }
}
