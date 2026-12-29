import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/friend_player_row.dart';

/// Shows incoming friend requests (Accept / Decline) and outgoing requests (Cancel).
class FriendRequestsTab extends ConsumerWidget {
  const FriendRequestsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(socialProvider);
    final incoming = state.snapshot.incomingRequests;
    final outgoing = state.snapshot.outgoingRequests;

    if (state.isLoading && !state.hasLoaded) {
      return const Center(
        child: CircularProgressIndicator(color: SplodeColors.gold),
      );
    }

    if (incoming.isEmpty && outgoing.isEmpty) {
      return const SocialEmptyState(
        icon: Icons.mark_email_read_outlined,
        title: 'All Caught Up',
        message: 'Incoming and sent friend requests will appear here.',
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
          if (incoming.isNotEmpty) ...[
            _RequestsHeading('INCOMING (${incoming.length})'),
            const SizedBox(height: 10),
            for (final req in incoming) ...[
              FriendPlayerRow(
                username: req.username,
                avatarUrl: req.avatarUrl,
                isGuest: req.isGuest,
                subtitle: '${req.blastPoints} BP · Wants to be friends',
                trailing: state.busyIds.contains(req.userId)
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
                          IconButton(
                            tooltip: 'Decline',
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white54,
                              size: 20,
                            ),
                            onPressed: () async {
                              final res = await ref
                                  .read(socialProvider.notifier)
                                  .respondRequest(
                                    friendshipId: req.friendshipId,
                                    userId: req.userId,
                                    accept: false,
                                  );
                              if (!context.mounted) return;
                              SplodeSnackbar.show(
                                context: context,
                                message: res.error ??
                                    'Declined ${req.username}.',
                                type: res.error != null
                                    ? SnackbarType.error
                                    : SnackbarType.info,
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Accept',
                            style: IconButton.styleFrom(
                              backgroundColor: SplodeColors.gold.withValues(
                                alpha: 0.16,
                              ),
                            ),
                            icon: const Icon(
                              Icons.check_rounded,
                              color: SplodeColors.goldHighlight,
                              size: 20,
                            ),
                            onPressed: () async {
                              final res = await ref
                                  .read(socialProvider.notifier)
                                  .respondRequest(
                                    friendshipId: req.friendshipId,
                                    userId: req.userId,
                                    accept: true,
                                  );
                              if (!context.mounted) return;
                              SplodeSnackbar.show(
                                context: context,
                                message: res.error ??
                                    'You and ${req.username} are now friends!',
                                type: res.error != null
                                    ? SnackbarType.error
                                    : SnackbarType.success,
                              );
                            },
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (outgoing.isNotEmpty) ...[
            if (incoming.isNotEmpty) const SizedBox(height: 14),
            _RequestsHeading('SENT (${outgoing.length})'),
            const SizedBox(height: 10),
            for (final req in outgoing) ...[
              FriendPlayerRow(
                username: req.username,
                avatarUrl: req.avatarUrl,
                isGuest: req.isGuest,
                subtitle: '${req.blastPoints} BP · Pending approval',
                trailing: state.busyIds.contains(req.userId)
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: SplodeColors.gold,
                        ),
                      )
                    : TextButton(
                        onPressed: () async {
                          final res = await ref
                              .read(socialProvider.notifier)
                              .cancelRequest(
                                friendshipId: req.friendshipId,
                                userId: req.userId,
                              );
                          if (!context.mounted) return;
                          SplodeSnackbar.show(
                            context: context,
                            message: res.error ??
                                'Cancelled request to ${req.username}.',
                            type: res.error != null
                                ? SnackbarType.error
                                : SnackbarType.info,
                          );
                        },
                        child: Text(
                          'CANCEL',
                          style: SplodeTextStyles.outfit(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white54,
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

class _RequestsHeading extends StatelessWidget {
  final String text;

  const _RequestsHeading(this.text);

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
