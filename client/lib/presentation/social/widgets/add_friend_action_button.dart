import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

/// Reusable button for sending or accepting a friend request from post-match
/// and replay screens. Automatically hides itself for the signed-in user or
/// when blocked.
class AddFriendActionButton extends ConsumerWidget {
  final String? targetUserId;
  final String targetName;
  final bool compact;
  final bool iconOnly;

  const AddFriendActionButton({
    super.key,
    required this.targetUserId,
    required this.targetName,
    this.compact = false,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myId = ref.watch(currentUserProvider)?.id;
    final targetId = targetUserId;
    if (targetId == null ||
        targetId.isEmpty ||
        targetId == myId ||
        targetId.startsWith('deleted-seat-')) {
      return const SizedBox.shrink();
    }

    final socialState = ref.watch(socialProvider);
    if (socialState.snapshot.isBlocked(targetId)) {
      return const SizedBox.shrink();
    }

    final relation = socialState.snapshot.relationFor(targetId);
    final isBusy = socialState.busyIds.contains(targetId);
    final friendshipId = socialState.snapshot.friendshipIdFor(targetId);

    final (icon, label, color, enabled) = switch (relation) {
      FriendRelation.friends => (
        Icons.how_to_reg_rounded,
        'Friends',
        SplodeColors.teal,
        false,
      ),
      FriendRelation.outgoingPending => (
        Icons.schedule_rounded,
        'Request Sent',
        Colors.white54,
        false,
      ),
      FriendRelation.incomingPending => (
        Icons.person_add_alt_1_rounded,
        'Accept Friend',
        SplodeColors.goldHighlight,
        !isBusy && friendshipId != null,
      ),
      FriendRelation.none => (
        Icons.person_add_rounded,
        'Add Friend',
        SplodeColors.goldHighlight,
        !isBusy,
      ),
    };

    Future<void> onPressed() async {
      final notifier = ref.read(socialProvider.notifier);
      final res = relation == FriendRelation.incomingPending &&
              friendshipId != null
          ? await notifier.respondRequest(
              friendshipId: friendshipId,
              userId: targetId,
              accept: true,
            )
          : await notifier.sendRequest(targetId);

      if (!context.mounted) return;
      final message = res.error ??
          (res.status == 'accepted'
              ? 'You and $targetName are now friends!'
              : 'Friend request sent to $targetName.');
      SplodeSnackbar.show(
        context: context,
        message: message,
        type: res.error != null ? SnackbarType.error : SnackbarType.success,
      );
    }

    if (iconOnly) {
      return Tooltip(
        message: label,
        child: Material(
          color: color.withValues(alpha: enabled ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: color.withValues(alpha: enabled ? 0.55 : 0.25),
                  width: 1,
                ),
              ),
              child: isBusy
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : Icon(
                      relation == FriendRelation.none
                          ? Icons.add_rounded
                          : icon,
                      size: relation == FriendRelation.none ? 18 : 15,
                      color: color,
                    ),
            ),
          ),
        ),
      );
    }

    return OutlinedButton.icon(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        disabledForegroundColor: color,
        side: BorderSide(color: color.withValues(alpha: enabled ? 0.45 : 0.25)),
        backgroundColor: color.withValues(alpha: 0.08),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: compact ? 6 : 10,
        ),
        minimumSize: Size(0, compact ? 32 : 42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: isBusy
          ? SizedBox(
              width: compact ? 14 : 16,
              height: compact ? 14 : 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(icon, size: compact ? 15 : 18),
      label: Text(
        label,
        style: SplodeTextStyles.outfit(
          fontSize: compact ? 12 : 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
