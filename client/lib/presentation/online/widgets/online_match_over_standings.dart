import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/add_friend_action_button.dart';

/// Ordered placement entry for the post-match standings card.
class MatchStandingEntry {
  final int rank;
  final OnlinePlayer player;
  final bool isWinner;

  const MatchStandingEntry({
    required this.rank,
    required this.player,
    required this.isWinner,
  });
}

/// Orders players from `#1` (winner) down to last place using the reverse
/// chronological order of [eliminatedPlayers].
List<MatchStandingEntry> computeMatchStandings({
  required List<OnlinePlayer> players,
  required String? winnerId,
  required List<String> eliminatedPlayers,
}) {
  final sorted = List<OnlinePlayer>.from(players)
    ..sort((a, b) {
      final aWin = a.userId == winnerId;
      final bWin = b.userId == winnerId;
      if (aWin != bWin) return aWin ? -1 : 1;

      final aElimIdx = eliminatedPlayers.lastIndexOf(a.userId);
      final bElimIdx = eliminatedPlayers.lastIndexOf(b.userId);
      if (aElimIdx != bElimIdx) {
        if (aElimIdx == -1) return -1;
        if (bElimIdx == -1) return 1;
        // Later elimination lasted longer -> better placement.
        return bElimIdx.compareTo(aElimIdx);
      }
      return a.seatIndex.compareTo(b.seatIndex);
    });

  return [
    for (int i = 0; i < sorted.length; i++)
      MatchStandingEntry(
        rank: i + 1,
        player: sorted[i],
        isWinner: sorted[i].userId == winnerId,
      ),
  ];
}

/// Compact `#1..#4` post-match standings list with inline `+` friend buttons.
class OnlineMatchOverStandings extends ConsumerWidget {
  final List<OnlinePlayer> players;
  final String? winnerId;
  final List<String> eliminatedPlayers;
  final String? myUserId;

  const OnlineMatchOverStandings({
    super.key,
    required this.players,
    required this.winnerId,
    required this.eliminatedPlayers,
    required this.myUserId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standings = computeMatchStandings(
      players: players,
      winnerId: winnerId,
      eliminatedPlayers: eliminatedPlayers,
    );
    final socialSnapshot = ref.watch(socialProvider).snapshot;
    final hasAddable = players.any(
      (p) =>
          p.userId != myUserId &&
          !socialSnapshot.isBlocked(p.userId) &&
          socialSnapshot.relationFor(p.userId) == FriendRelation.none,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'STANDINGS',
              style: SplodeTextStyles.outfit(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Colors.white54,
                letterSpacing: 1.8,
              ),
            ),
            const Spacer(),
            if (hasAddable)
              Text(
                'Tap + to add',
                style: SplodeTextStyles.inter(
                  fontSize: 10.5,
                  color: SplodeColors.gold.withValues(alpha: 0.85),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < standings.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _StandingRow(
            entry: standings[i],
            isMe: standings[i].player.userId == myUserId,
          ),
        ],
      ],
    );
  }
}

class _StandingRow extends StatelessWidget {
  final MatchStandingEntry entry;
  final bool isMe;

  const _StandingRow({required this.entry, required this.isMe});

  @override
  Widget build(BuildContext context) {
    final player = entry.player;
    final isWinner = entry.isWinner;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isWinner
            ? SplodeColors.gold.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isWinner
              ? SplodeColors.gold.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.08),
          width: isWinner ? 1.2 : 0.9,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '#${entry.rank}',
              style: SplodeTextStyles.outfit(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: isWinner ? SplodeColors.goldHighlight : Colors.white54,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: player.color,
              shape: BoxShape.circle,
              boxShadow: isWinner
                  ? [
                      BoxShadow(
                        color: player.color.withValues(alpha: 0.65),
                        blurRadius: 6,
                      ),
                    ]
                  : const [],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isMe ? '${player.username} (You)' : player.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SplodeTextStyles.outfit(
                fontSize: 13,
                fontWeight: isWinner ? FontWeight.w800 : FontWeight.w600,
                color: isWinner ? SplodeColors.goldHighlight : Colors.white,
              ),
            ),
          ),
          if (isWinner) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.emoji_events_rounded,
              size: 16,
              color: SplodeColors.gold,
            ),
          ],
          if (!isMe) ...[
            const SizedBox(width: 8),
            AddFriendActionButton(
              targetUserId: player.userId,
              targetName: player.username,
              iconOnly: true,
            ),
          ],
        ],
      ),
    );
  }
}
