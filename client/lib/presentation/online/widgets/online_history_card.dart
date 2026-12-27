import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/core/utils/online_history_player_color.dart';

/// Refined Minimal Compact match row: two crisp typographic lines, subtle
/// tapered accent bar, opponent orb dot, tabular BP delta, and hairline chevron.
class OnlineHistoryCard extends StatelessWidget {
  final OnlineHistoryMatch match;
  final String? currentUserId;
  final VoidCallback onTap;

  const OnlineHistoryCard({
    super.key,
    required this.match,
    required this.currentUserId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final result = match.resultFor(currentUserId);
    final isWin = result == 'win';
    final isDraw = result == 'draw';

    final accent = isWin
        ? SplodeColors.gold
        : (isDraw ? Colors.white54 : SplodeColors.defeat);
    final outcomeLabel = isWin ? 'Victory' : (isDraw ? 'Draw' : 'Defeat');

    final mine = match.playerFor(currentUserId);
    final opponents = match.opponentsOf(currentUserId);
    final opponent = opponents.isNotEmpty ? opponents.first : null;
    final opponentName = opponent?.username ?? 'Opponent';
    final opponentColor = opponent?.color ?? SplodeColors.cream;
    final isMultiRoom = match.isMultiplayerRoom;
    final titleText = isMultiRoom
        ? (match.isCustomRoom
              ? 'Room ${match.roomCode} · ${match.players.length}P'
              : '${match.players.length}-Player Match')
        : 'vs $opponentName';
    final modeLabel = match.isCustomRoom
        ? 'ROOM'
        : (match.isRanked ? 'RANKED' : 'CASUAL');
    final modeColor = match.isCustomRoom
        ? SplodeColors.teal.withValues(alpha: 0.9)
        : (match.isRanked
              ? SplodeColors.gold.withValues(alpha: 0.78)
              : Colors.white38);

    final delta = mine?.ratingDelta ?? 0;
    final bpText = match.isRanked
        ? '${delta >= 0 ? '+' : ''}$delta BP'
        : 'UNRATED';
    final bpColor = !match.isRanked
        ? Colors.white38
        : (delta > 0
              ? SplodeColors.goldHighlight
              : (delta < 0 ? SplodeColors.defeat : Colors.white60));

    final moveLabel = match.turnCount == 1
        ? '1 move'
        : '${match.turnCount} moves';
    final dateLabel = DateFormat(
      'MMM d, h:mm a',
    ).format(match.completedAt.toLocal());

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      splashColor: accent.withValues(alpha: 0.10),
      highlightColor: accent.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Subtle tapered accent bar
              Container(
                width: 3,
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accent.withValues(alpha: 0.35),
                      accent,
                      accent.withValues(alpha: 0.35),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Line 1: orb dot(s) + title | BP delta + subtle chevron
                    Row(
                      children: [
                        if (isMultiRoom)
                          _PlayerDotCluster(players: match.players)
                        else
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: opponentColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: opponentColor.withValues(alpha: 0.45),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            titleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SplodeTextStyles.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          bpText,
                          style: SplodeTextStyles.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: bpColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: Colors.white24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    // Line 2: colored outcome · reason · moves · mode | date
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    outcomeLabel,
                                    style: SplodeTextStyles.inter(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: accent.withValues(alpha: 0.92),
                                    ),
                                  ),
                                  Text(
                                    ' · ${match.endReasonLabel} · $moveLabel · ',
                                    style: SplodeTextStyles.inter(
                                      fontSize: 11.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.48,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    modeLabel,
                                    style: SplodeTextStyles.inter(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: modeColor,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          dateLabel,
                          style: SplodeTextStyles.inter(
                            fontSize: 11,
                            color: Colors.white38,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerDotCluster extends StatelessWidget {
  final List<OnlineHistoryPlayer> players;

  const _PlayerDotCluster({required this.players});

  @override
  Widget build(BuildContext context) {
    final visible = players.take(4).toList(growable: false);
    final width = 7.0 + ((visible.length - 1) * 5.0);
    return SizedBox(
      width: width,
      height: 10,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          for (int i = 0; i < visible.length; i++)
            Positioned(
              left: i * 5.0,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: visible[i].color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: SplodeColors.background,
                    width: 0.8,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
