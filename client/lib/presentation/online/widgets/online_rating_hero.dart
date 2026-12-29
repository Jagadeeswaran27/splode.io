import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Clean centerpiece displaying the player's competitive Blast Points (BP).
class OnlineRatingHero extends StatelessWidget {
  final String? username;
  final int? blastPoints;
  final bool isOnline;
  final Color accentColor;

  const OnlineRatingHero({
    super.key,
    required this.username,
    required this.blastPoints,
    required this.isOnline,
    this.accentColor = SplodeColors.gold,
  });

  static const _emerald = Color(0xFF10B981);
  static const _rose = SplodeColors.danger;

  @override
  Widget build(BuildContext context) {
    final statusColor = isOnline ? _emerald : _rose;
    final trimmedName = username?.trim() ?? '';
    final label = trimmedName.isNotEmpty
        ? trimmedName.toUpperCase()
        : (isOnline ? 'LOADING...' : 'OFFLINE');
    final ratingText = blastPoints != null ? '$blastPoints' : '—';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor,
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withValues(alpha: 0.55),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white60,
                    letterSpacing: 2.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                ratingText,
                style: SplodeTextStyles.outfit(
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.0,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(width: 8),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: SplodeTextStyles.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                  letterSpacing: 1.5,
                ),
                child: const Text('BP'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
