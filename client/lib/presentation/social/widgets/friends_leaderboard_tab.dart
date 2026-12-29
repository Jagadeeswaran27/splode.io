import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/core/widgets/splode_avatar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/friend_h2h_sheet.dart';
import 'package:client/presentation/social/widgets/friend_player_row.dart';

/// Displays the signed-in player and accepted friends ranked by Blast Points.
class FriendsLeaderboardTab extends ConsumerWidget {
  final VoidCallback onAddTap;

  const FriendsLeaderboardTab({super.key, required this.onAddTap});

  Color _rankColor(int rank) {
    return switch (rank) {
      1 => SplodeColors.goldHighlight,
      2 => const Color(0xFFCBD5E1),
      3 => const Color(0xFFCD7F32),
      _ => Colors.white54,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leaderboardAsync = ref.watch(friendsLeaderboardProvider);

    return leaderboardAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: SplodeColors.gold),
      ),
      error: (_, _) => SocialEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Could Not Load Leaderboard',
        message: 'Check your connection and try again.',
        action: TextButton(
          onPressed: () => ref.invalidate(friendsLeaderboardProvider),
          child: Text(
            'RETRY',
            style: SplodeTextStyles.outfit(
              color: SplodeColors.gold,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return const SocialEmptyState(
            icon: Icons.leaderboard_outlined,
            title: 'No Rankings Yet',
            message: 'Add friends to see how your Blast Points stack up.',
          );
        }

        final hasOnlyMe = entries.length == 1 && entries.first.isMe;

        return RefreshIndicator(
          color: SplodeColors.gold,
          backgroundColor: SplodeColors.surfaceElevated,
          onRefresh: () async {
            ref.invalidate(friendsLeaderboardProvider);
            await ref.read(friendsLeaderboardProvider.future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            children: [
              for (final entry in entries) ...[
                _LeaderboardRow(
                  entry: entry,
                  rankColor: _rankColor(entry.rank),
                  onTap: entry.isMe
                      ? null
                      : () => showFriendH2hSheet(
                          context,
                          friendUserId: entry.userId,
                          username: entry.username,
                          avatarUrl: entry.avatarUrl,
                          blastPoints: entry.blastPoints,
                          totalWins: entry.totalWins,
                          totalLosses: entry.totalLosses,
                          isGuest: entry.isGuest,
                        ),
                ),
                const SizedBox(height: 10),
              ],
              if (hasOnlyMe)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SocialEmptyState(
                    icon: Icons.group_add_outlined,
                    title: 'Invite Friends to Compete',
                    message:
                        'Add friends to compare BP rankings and track head-to-head records.',
                    action: TextButton.icon(
                      onPressed: onAddTap,
                      style: TextButton.styleFrom(
                        foregroundColor: SplodeColors.goldHighlight,
                      ),
                      icon: const Icon(Icons.person_add_rounded, size: 18),
                      label: Text(
                        'FIND PLAYERS',
                        style: SplodeTextStyles.outfit(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final FriendLeaderboardEntry entry;
  final Color rankColor;
  final VoidCallback? onTap;

  const _LeaderboardRow({
    required this.entry,
    required this.rankColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = entry.isMe
        ? SplodeColors.gold.withValues(alpha: 0.45)
        : Colors.white.withValues(alpha: 0.10);
    final bgColor = entry.isMe
        ? SplodeColors.gold.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.03);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Text(
                  '#${entry.rank}',
                  style: SplodeTextStyles.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: rankColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SplodeAvatar(
                avatarUrl: entry.avatarUrl,
                radius: 17,
                isGuest: entry.isGuest,
                accentColor: entry.isMe ? SplodeColors.gold : Colors.white54,
                iconColor: entry.isMe
                    ? SplodeColors.goldHighlight
                    : Colors.white70,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SplodeTextStyles.outfit(
                              fontSize: 15,
                              fontWeight: entry.isMe
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: entry.isMe
                                  ? SplodeColors.goldHighlight
                                  : Colors.white,
                            ),
                          ),
                        ),
                        if (entry.isMe) ...[
                          const SizedBox(width: 6),
                          Text(
                            'YOU',
                            style: SplodeTextStyles.inter(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: SplodeColors.gold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.totalWins}W ${entry.totalLosses}L'
                      '${!entry.isMe && entry.hasH2h ? ' · H2H ${entry.h2hLabel}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SplodeTextStyles.inter(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.5),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${entry.blastPoints} BP',
                style: SplodeTextStyles.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: entry.isMe
                      ? SplodeColors.goldHighlight
                      : Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (!entry.isMe) ...[
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: Colors.white24,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
