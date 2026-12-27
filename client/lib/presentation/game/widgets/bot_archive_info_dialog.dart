import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';

/// Displays what VS Bot match data is stored in the database and what is skipped.
Future<void> showBotArchiveInfoDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => SplodeDialog(
      title: 'What Gets Saved',
      icon: Icons.info_outline_rounded,
      iconColor: SplodeColors.gold,
      borderColor: SplodeColors.gold.withValues(alpha: 0.3),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoSection(
              heading: 'SAVED IN DATABASE',
              accent: SplodeColors.teal,
              icon: Icons.check_circle_outline_rounded,
              items: [
                'Finished VS Bot matches (Easy, Medium, Hard, Expert — win or loss).',
                'Resigned ranked bot matches (Hard & Expert, after at least 1 move).',
                'Difficulty, result, mode (ranked/casual), BP change, board size, turn count, and date/time.',
                'Move history for replay (up to 500 moves; offline games sync once back online).',
              ],
            ),
            SizedBox(height: 16),
            _InfoSection(
              heading: 'NOT SAVED',
              accent: SplodeColors.defeat,
              icon: Icons.do_not_disturb_on_outlined,
              items: [
                'Resigned casual bot matches (Easy, Medium, or unranked Hard/Expert).',
                'Matches quit before any move is made.',
                'Human-only Pass & Play matches.',
                'Academy tutorial matches.',
                'Custom player names or custom seat colors (replays use standard VS Bot colors).',
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(
            'GOT IT',
            style: SplodeTextStyles.outfit(
              color: SplodeColors.gold,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InfoSection extends StatelessWidget {
  final String heading;
  final Color accent;
  final IconData icon;
  final List<String> items;

  const _InfoSection({
    required this.heading,
    required this.accent,
    required this.icon,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                heading,
                style: SplodeTextStyles.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  letterSpacing: 1.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.75),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item,
                    style: SplodeTextStyles.inter(
                      fontSize: 12.5,
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
