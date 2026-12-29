import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/friend_code_card.dart';
import 'package:client/presentation/social/widgets/friend_player_row.dart';

/// Search by username or 6-char friend code (with or without `SPL-` prefix).
class AddFriendTab extends ConsumerStatefulWidget {
  const AddFriendTab({super.key});

  @override
  ConsumerState<AddFriendTab> createState() => _AddFriendTabState();
}

class _AddFriendTabState extends ConsumerState<AddFriendTab> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      ref.read(socialProvider.notifier).searchPlayers(value);
    });
  }

  void _submitNow() {
    _debounce?.cancel();
    ref.read(socialProvider.notifier).searchPlayers(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(socialProvider);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      children: [
        FriendCodeCard(displayCode: state.snapshot.displayFriendCode),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          onChanged: _onChanged,
          onSubmitted: (_) => _submitNow(),
          textInputAction: TextInputAction.search,
          style: SplodeTextStyles.inter(color: Colors.white, fontSize: 14.5),
          cursorColor: SplodeColors.gold,
          decoration: InputDecoration(
            hintText: 'Search username or SPL-K7M9P2',
            hintStyle: SplodeTextStyles.inter(
              color: Colors.white38,
              fontSize: 14,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: Colors.white54,
              size: 20,
            ),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white54,
                      size: 18,
                    ),
                    onPressed: () {
                      _debounce?.cancel();
                      _controller.clear();
                      ref.read(socialProvider.notifier).clearSearch();
                      setState(() {});
                    },
                  ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.04),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: SplodeColors.gold,
                width: 1.2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (state.isSearching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: CircularProgressIndicator(color: SplodeColors.gold),
            ),
          )
        else if (state.searchError != null)
          SocialEmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Search Error',
            message: state.searchError!,
          )
        else if (state.searchQuery.length < 2)
          const SocialEmptyState(
            icon: Icons.person_search_rounded,
            title: 'Find Friends',
            message:
                'Type at least 2 characters of a username or paste a friend code.',
          )
        else if (state.searchResults.isEmpty)
          SocialEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No Players Found',
            message: 'No players matched "${state.searchQuery}".',
          )
        else
          for (final player in state.searchResults) ...[
            FriendPlayerRow(
              username: player.username,
              avatarUrl: player.avatarUrl,
              isGuest: player.isGuest,
              subtitle: '${player.blastPoints} BP',
              trailing: _buildAction(context, player, state.busyIds),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildAction(
    BuildContext context,
    PlayerSearchResult player,
    Set<String> busyIds,
  ) {
    if (busyIds.contains(player.userId)) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: SplodeColors.gold,
        ),
      );
    }

    final notifier = ref.read(socialProvider.notifier);

    switch (player.relation) {
      case FriendRelation.friends:
        return Text(
          'FRIENDS',
          style: SplodeTextStyles.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: SplodeColors.teal,
            letterSpacing: 1.0,
          ),
        );
      case FriendRelation.outgoingPending:
        return Text(
          'PENDING',
          style: SplodeTextStyles.outfit(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Colors.white54,
            letterSpacing: 1.0,
          ),
        );
      case FriendRelation.incomingPending:
        return _ActionChip(
          label: 'ACCEPT',
          onTap: player.friendshipId == null
              ? null
              : () async {
                  final res = await notifier.respondRequest(
                    friendshipId: player.friendshipId!,
                    userId: player.userId,
                    accept: true,
                  );
                  if (!context.mounted) return;
                  SplodeSnackbar.show(
                    context: context,
                    message: res.error ??
                        'You and ${player.username} are now friends!',
                    type: res.error != null
                        ? SnackbarType.error
                        : SnackbarType.success,
                  );
                },
        );
      case FriendRelation.none:
        return _ActionChip(
          label: 'ADD',
          onTap: () async {
            final res = await notifier.sendRequest(player.userId);
            if (!context.mounted) return;
            final msg = res.error ??
                (res.status == 'accepted'
                    ? 'You and ${player.username} are now friends!'
                    : 'Request sent to ${player.username}.');
            SplodeSnackbar.show(
              context: context,
              message: msg,
              type: res.error != null
                  ? SnackbarType.error
                  : SnackbarType.success,
            );
          },
        );
    }
  }
}

class _ActionChip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _ActionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: SplodeColors.goldHighlight,
        backgroundColor: SplodeColors.gold.withValues(alpha: 0.14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: SplodeColors.gold.withValues(alpha: 0.38)),
        ),
      ),
      child: Text(
        label,
        style: SplodeTextStyles.outfit(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}
