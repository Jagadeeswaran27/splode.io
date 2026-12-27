import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/social/widgets/add_friend_action_button.dart';

/// Frosted overlay shown when an online match finishes.
class OnlineMatchOverOverlay extends StatelessWidget {
  final OnlineMatchResult result;
  final String? myUserId;
  final String? opponentUserId;
  final String? opponentName;
  final VoidCallback onDone;

  const OnlineMatchOverOverlay({
    super.key,
    required this.result,
    required this.myUserId,
    this.opponentUserId,
    this.opponentName,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final myResult = myUserId != null ? result.resultFor(myUserId!) : null;
    final isWin = myResult?.result == 'win';
    final isDraw = myResult?.result == 'draw';

    final title = isDraw ? 'DRAW' : (isWin ? 'VICTORY' : 'DEFEAT');
    final accent = isDraw
        ? Colors.white70
        : (isWin ? SplodeColors.gold : SplodeColors.danger);
    final reasonText = switch (result.endReason) {
      'resign' => 'By resignation',
      'timeout' => 'By timeout',
      'abandon' => 'Opponent disconnected',
      'draw' => 'Draw',
      _ => 'Board cleared',
    };

    final delta = myResult?.ratingDelta ?? 0;
    final deltaText = delta >= 0 ? '+$delta BP' : '$delta BP';

    return Positioned.fill(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          color: Colors.black.withValues(alpha: 0.45),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 30,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF161513).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.16),
                      blurRadius: 36,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: SplodeTextStyles.outfit(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: accent,
                        letterSpacing: 4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reasonText,
                      style: SplodeTextStyles.inter(
                        fontSize: 13,
                        color: Colors.white60,
                      ),
                    ),
                    if (result.mode == 'ranked') ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          deltaText,
                          style: SplodeTextStyles.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (myResult != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${myResult.ratingBefore} → ${myResult.ratingAfter} BP',
                          style: SplodeTextStyles.inter(
                            fontSize: 12,
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ],
                    if (opponentUserId != null) ...[
                      const SizedBox(height: 18),
                      AddFriendActionButton(
                        targetUserId: opponentUserId,
                        targetName: opponentName ?? 'Opponent',
                        compact: true,
                      ),
                    ],
                    const SizedBox(height: 20),
                    AuthButton(
                      text: 'Back to Arena',
                      icon: const Icon(Icons.replay_rounded),
                      style: AuthButtonStyle.primary,
                      onPressed: onDone,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
