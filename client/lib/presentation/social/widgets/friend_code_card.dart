import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';

/// Compact card displaying the player's immutable 6-char friend code with copy support.
class FriendCodeCard extends StatelessWidget {
  final String displayCode;

  const FriendCodeCard({super.key, required this.displayCode});

  Future<void> _copy(BuildContext context) async {
    if (displayCode.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: displayCode));
    if (!context.mounted) return;
    SplodeSnackbar.show(
      context: context,
      message: 'Friend code $displayCode copied!',
      type: SnackbarType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasCode = displayCode.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withValues(alpha: 0.03),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.28),
          width: 1,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            SplodeColors.gold.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.01),
          ],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: SplodeColors.gold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: SplodeColors.gold.withValues(alpha: 0.32),
              ),
            ),
            child: const Icon(
              Icons.badge_rounded,
              color: SplodeColors.goldHighlight,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'YOUR FRIEND CODE',
                  style: SplodeTextStyles.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(alpha: 0.5),
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasCode ? displayCode : '------',
                  style: SplodeTextStyles.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: SplodeColors.goldHighlight,
                    letterSpacing: 2.2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: hasCode ? () => _copy(context) : null,
            style: TextButton.styleFrom(
              foregroundColor: SplodeColors.goldHighlight,
              backgroundColor: SplodeColors.gold.withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: SplodeColors.gold.withValues(alpha: 0.36),
                ),
              ),
            ),
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: Text(
              'COPY',
              style: SplodeTextStyles.outfit(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
