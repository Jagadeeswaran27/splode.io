import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/models/online_lobby_models.dart';

/// Displays a seated player or an open waiting seat inside the room lobby.
class OnlineRoomPlayerTile extends StatelessWidget {
  final int seatNumber;
  final OnlineLobbyPlayer? player;
  final bool isMe;

  const OnlineRoomPlayerTile({
    super.key,
    required this.seatNumber,
    required this.player,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final p = player;
    if (p == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24, width: 1.5),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'Slot $seatNumber — Waiting for player...',
              style: SplodeTextStyles.inter(
                fontSize: 13,
                color: Colors.white38,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.color.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.color,
              boxShadow: [
                BoxShadow(
                  color: p.color.withValues(alpha: 0.55),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isMe ? '${p.username} (You)' : p.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SplodeTextStyles.outfit(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          if (p.isHost)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: SplodeColors.gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: SplodeColors.gold.withValues(alpha: 0.55),
                ),
              ),
              child: Text(
                'HOST',
                style: SplodeTextStyles.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: SplodeColors.goldHighlight,
                  letterSpacing: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
