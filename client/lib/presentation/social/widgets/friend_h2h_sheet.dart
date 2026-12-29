import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/core/widgets/splode_avatar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

/// Opens the royal modal sheet showing head-to-head W-L-D stats vs a friend.
Future<void> showFriendH2hSheet(
  BuildContext context, {
  required String friendUserId,
  required String username,
  String? avatarUrl,
  required int blastPoints,
  required int totalWins,
  required int totalLosses,
  required bool isGuest,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => FriendH2hSheet(
      friendUserId: friendUserId,
      username: username,
      avatarUrl: avatarUrl,
      blastPoints: blastPoints,
      totalWins: totalWins,
      totalLosses: totalLosses,
      isGuest: isGuest,
    ),
  );
}

class FriendH2hSheet extends ConsumerWidget {
  final String friendUserId;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final int totalWins;
  final int totalLosses;
  final bool isGuest;

  const FriendH2hSheet({
    super.key,
    required this.friendUserId,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.totalWins,
    required this.totalLosses,
    required this.isGuest,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(friendH2hStatsProvider(friendUserId));

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SplodeColors.gold.withValues(alpha: 0.28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SplodeAvatar(
                  avatarUrl: avatarUrl,
                  radius: 22,
                  isGuest: isGuest,
                  accentColor: SplodeColors.gold,
                  iconColor: SplodeColors.goldHighlight,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SplodeTextStyles.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '$blastPoints BP · ${totalWins}W ${totalLosses}L overall',
                        style: SplodeTextStyles.inter(
                          fontSize: 12,
                          color: Colors.white54,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'HEAD-TO-HEAD',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: SplodeColors.gold,
                letterSpacing: 2.2,
              ),
            ),
            const SizedBox(height: 12),
            statsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: SplodeColors.gold),
                ),
              ),
              error: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Could not load head-to-head stats.',
                  textAlign: TextAlign.center,
                  style: SplodeTextStyles.inter(color: Colors.white54),
                ),
              ),
              data: (stats) => _StatsBody(stats: stats),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsBody extends StatelessWidget {
  final FriendH2hStats stats;

  const _StatsBody({required this.stats});

  @override
  Widget build(BuildContext context) {
    if (stats.totalMatches == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Text(
          'No online matches played together yet.',
          textAlign: TextAlign.center,
          style: SplodeTextStyles.inter(fontSize: 13, color: Colors.white54),
        ),
      );
    }

    final winPct = (stats.winRate * 100).round();
    final lastDate = stats.lastPlayedAt != null
        ? DateFormat('MMM d, y').format(stats.lastPlayedAt!.toLocal())
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _StatPill('WINS', '${stats.wins}', SplodeColors.goldHighlight),
                  _StatPill('LOSSES', '${stats.losses}', SplodeColors.defeat),
                  _StatPill('DRAWS', '${stats.draws}', Colors.white60),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      if (stats.wins > 0)
                        Expanded(
                          flex: stats.wins,
                          child: const ColoredBox(color: SplodeColors.gold),
                        ),
                      if (stats.draws > 0)
                        Expanded(
                          flex: stats.draws,
                          child: const ColoredBox(color: Colors.white38),
                        ),
                      if (stats.losses > 0)
                        Expanded(
                          flex: stats.losses,
                          child: const ColoredBox(color: SplodeColors.defeat),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$winPct% win rate · ${stats.totalMatches} '
                '${stats.totalMatches == 1 ? 'match' : 'matches'}',
                style: SplodeTextStyles.inter(
                  fontSize: 11.5,
                  color: Colors.white54,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Ranked: ${stats.rankedWins}W · ${stats.rankedLosses}L · ${stats.rankedDraws}D',
                style: SplodeTextStyles.inter(
                  fontSize: 12,
                  color: Colors.white70,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (lastDate != null)
              Text(
                'Last: $lastDate',
                style: SplodeTextStyles.inter(
                  fontSize: 11.5,
                  color: Colors.white38,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatPill(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: SplodeTextStyles.outfit(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: SplodeTextStyles.inter(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white54,
            letterSpacing: 1.4,
          ),
        ),
      ],
    );
  }
}
