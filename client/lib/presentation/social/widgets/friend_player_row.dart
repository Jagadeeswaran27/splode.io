import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';

/// Shared compact row card for accepted friends, requests, search results,
/// and blocked users.
class FriendPlayerRow extends StatelessWidget {
  final String username;
  final String subtitle;
  final bool isGuest;
  final bool isMuted;
  final FriendPresenceStatus? presenceStatus;
  final Widget trailing;

  const FriendPlayerRow({
    super.key,
    required this.username,
    required this.subtitle,
    this.isGuest = false,
    this.isMuted = false,
    this.presenceStatus,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final accent = isMuted ? Colors.white38 : SplodeColors.gold;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: isMuted ? 0.06 : 0.10),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.14),
                child: Icon(
                  isGuest ? Icons.person_outline_rounded : Icons.person_rounded,
                  color: isMuted ? Colors.white38 : SplodeColors.goldHighlight,
                  size: 20,
                ),
              ),
              if (presenceStatus != null)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: switch (presenceStatus!) {
                        FriendPresenceStatus.online => const Color(0xFF22C55E),
                        FriendPresenceStatus.inMatch => SplodeColors.gold,
                        FriendPresenceStatus.offline => Colors.white24,
                      },
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: SplodeColors.background,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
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
                        username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SplodeTextStyles.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isMuted ? Colors.white60 : Colors.white,
                        ),
                      ),
                    ),
                    if (isGuest) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Text(
                          'GUEST',
                          style: SplodeTextStyles.inter(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white54,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }
}

/// Shared empty/error state card for social tab views.
class SocialEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const SocialEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Icon(icon, size: 26, color: Colors.white38),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: SplodeTextStyles.outfit(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: SplodeTextStyles.inter(
                fontSize: 13,
                color: Colors.white54,
                height: 1.4,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
