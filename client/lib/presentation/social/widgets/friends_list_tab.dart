import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/core/utils/relative_time.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/challenge_friend_sheet.dart';
import 'package:client/presentation/social/widgets/friend_code_card.dart';
import 'package:client/presentation/social/widgets/friend_h2h_sheet.dart';
import 'package:client/presentation/social/widgets/friend_player_row.dart';

enum _FriendMenuAction { remove, block }

/// Displays the user's friend code, accepted friends list, and blocked players.
class FriendsListTab extends ConsumerStatefulWidget {
  final VoidCallback onAddTap;

  const FriendsListTab({super.key, required this.onAddTap});

  @override
  ConsumerState<FriendsListTab> createState() => _FriendsListTabState();
}

class _FriendsListTabState extends ConsumerState<FriendsListTab> {
  Timer? _clockTicker;

  @override
  void initState() {
    super.initState();
    // Single shared ticker refreshes relative "Last seen" text without per-row timers.
    _clockTicker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTicker?.cancel();
    super.dispose();
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    FriendEntry friend,
    _FriendMenuAction action,
  ) async {
    final notifier = ref.read(socialProvider.notifier);

    if (action == _FriendMenuAction.remove) {
      final confirm = await showSplodeConfirmDialog(
        context: context,
        title: 'Remove Friend?',
        message: 'Remove ${friend.username} from your friends list?',
        confirmLabel: 'REMOVE',
        confirmColor: SplodeColors.danger,
      );
      if (!confirm) return;
      final res = await notifier.removeFriend(friend.userId);
      if (!context.mounted) return;
      SplodeSnackbar.show(
        context: context,
        message: res.error ?? 'Removed ${friend.username}.',
        type: res.error != null ? SnackbarType.error : SnackbarType.info,
      );
      return;
    }

    final confirm = await showSplodeConfirmDialog(
      context: context,
      title: 'Block Player?',
      icon: Icons.block_rounded,
      iconColor: SplodeColors.danger,
      message:
          'Block ${friend.username}? This removes them from your friends list and hides you from their search and requests.',
      confirmLabel: 'BLOCK',
      confirmColor: SplodeColors.danger,
    );
    if (!confirm) return;
    final res = await notifier.blockUser(friend.userId);
    if (!context.mounted) return;
    SplodeSnackbar.show(
      context: context,
      message: res.error ?? 'Blocked ${friend.username}.',
      type: res.error != null ? SnackbarType.error : SnackbarType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(socialProvider);
    final presence = ref.watch(
      presenceChallengeProvider.select((s) => s.statuses),
    );
    final lastSeenMap = ref.watch(
      presenceChallengeProvider.select((s) => s.lastSeen),
    );
    final friends = state.snapshot.friends;
    final blocked = state.snapshot.blockedUsers;

    if (state.isLoading && !state.hasLoaded) {
      return const Center(
        child: CircularProgressIndicator(color: SplodeColors.gold),
      );
    }

    if (state.errorMessage != null && !state.hasLoaded) {
      return SocialEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Could Not Load Friends',
        message: state.errorMessage!,
        action: TextButton(
          onPressed: () => ref.read(socialProvider.notifier).refresh(),
          child: Text(
            'RETRY',
            style: SplodeTextStyles.outfit(
              color: SplodeColors.gold,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: SplodeColors.gold,
      backgroundColor: SplodeColors.surfaceElevated,
      onRefresh: () => ref.read(socialProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        children: [
          FriendCodeCard(displayCode: state.snapshot.displayFriendCode),
          const SizedBox(height: 18),
          if (friends.isEmpty)
            SocialEmptyState(
              icon: Icons.group_outlined,
              title: 'No Friends Yet',
              message:
                  'Share your friend code or search players to start building your circle.',
              action: TextButton.icon(
                onPressed: widget.onAddTap,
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
            )
          else ...[
            _SectionHeading('FRIENDS (${friends.length})'),
            const SizedBox(height: 10),
            for (final friend in friends) ...[
              Builder(
                builder: (context) {
                  final status =
                      presence[friend.userId] ?? FriendPresenceStatus.offline;
                  final effectiveLastSeen =
                      lastSeenMap[friend.userId] ?? friend.lastSeenAt;
                  final String? statusText = switch (status) {
                    FriendPresenceStatus.online => 'Online',
                    FriendPresenceStatus.inMatch => 'In match',
                    FriendPresenceStatus.offline => effectiveLastSeen != null
                        ? formatLastSeen(effectiveLastSeen)
                        : null,
                  };
                  final Color? statusColor = switch (status) {
                    FriendPresenceStatus.online => const Color(0xFF22C55E),
                    FriendPresenceStatus.inMatch => SplodeColors.gold,
                    FriendPresenceStatus.offline => null,
                  };

                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => showFriendH2hSheet(
                      context,
                      friendUserId: friend.userId,
                      username: friend.username,
                      avatarUrl: friend.avatarUrl,
                      blastPoints: friend.blastPoints,
                      totalWins: friend.totalWins,
                      totalLosses: friend.totalLosses,
                      isGuest: friend.isGuest,
                    ),
                    child: FriendPlayerRow(
                      username: friend.username,
                      avatarUrl: friend.avatarUrl,
                      isGuest: friend.isGuest,
                      presenceStatus: status,
                      subtitle: '${friend.blastPoints} BP',
                      statusText: statusText,
                      statusColor: statusColor,
                      trailing: state.busyIds.contains(friend.userId)
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: SplodeColors.gold,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (status != FriendPresenceStatus.inMatch)
                                  IconButton(
                                    tooltip:
                                        status == FriendPresenceStatus.online
                                        ? 'Challenge to casual duel'
                                        : 'Invite to casual duel',
                                    padding: EdgeInsets.zero,
                                    constraints:
                                        const BoxConstraints.tightFor(
                                          width: 38,
                                          height: 38,
                                        ),
                                    style: IconButton.styleFrom(
                                      backgroundColor: SplodeColors.teal
                                          .withValues(
                                            alpha:
                                                status ==
                                                    FriendPresenceStatus.online
                                                ? 0.14
                                                : 0.08,
                                          ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    icon: Icon(
                                      Icons.bolt_rounded,
                                      color: status ==
                                              FriendPresenceStatus.online
                                          ? SplodeColors.teal
                                          : SplodeColors.teal.withValues(
                                              alpha: 0.75,
                                            ),
                                      size: 18,
                                    ),
                                    onPressed: () => showChallengeFriendSheet(
                                      context,
                                      friendUserId: friend.userId,
                                      friendName: friend.username,
                                    ),
                                  ),
                                PopupMenuButton<_FriendMenuAction>(
                                  color: SplodeColors.dialogBackground,
                                  tooltip: 'More options',
                                  onSelected: (action) => _handleMenuAction(
                                    context,
                                    ref,
                                    friend,
                                    action,
                                  ),
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: _FriendMenuAction.remove,
                                      child: Text(
                                        'Remove friend',
                                        style: SplodeTextStyles.inter(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: _FriendMenuAction.block,
                                      child: Text(
                                        'Block player',
                                        style: SplodeTextStyles.inter(
                                          color: SplodeColors.danger,
                                        ),
                                      ),
                                    ),
                                  ],
                                  child: const SizedBox(
                                    width: 34,
                                    height: 38,
                                    child: Center(
                                      child: Icon(
                                        Icons.more_vert_rounded,
                                        color: Colors.white54,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (blocked.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionHeading('BLOCKED (${blocked.length})'),
            const SizedBox(height: 10),
            for (final user in blocked) ...[
              FriendPlayerRow(
                username: user.username,
                avatarUrl: user.avatarUrl,
                subtitle: 'Blocked',
                isMuted: true,
                trailing: TextButton(
                  onPressed: state.busyIds.contains(user.userId)
                      ? null
                      : () async {
                          final res = await ref
                              .read(socialProvider.notifier)
                              .unblockUser(user.userId);
                          if (!context.mounted) return;
                          SplodeSnackbar.show(
                            context: context,
                            message: res.error ?? 'Unblocked ${user.username}.',
                            type: res.error != null
                                ? SnackbarType.error
                                : SnackbarType.info,
                          );
                        },
                  child: Text(
                    'UNBLOCK',
                    style: SplodeTextStyles.outfit(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white70,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String text;

  const _SectionHeading(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: SplodeTextStyles.outfit(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: 0.45),
          letterSpacing: 2.6,
        ),
      ),
    );
  }
}
