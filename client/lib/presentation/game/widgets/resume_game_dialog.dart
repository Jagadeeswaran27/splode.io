import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';

/// Modal dialog prompting the player whether to resume an unfinished game.
class ResumeGameDialog extends StatelessWidget {
  const ResumeGameDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) => const ResumeGameDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SplodeDialog(
      title: 'Resume Game?',
      borderColor: SplodeColors.gold.withValues(alpha: 0.35),
      content: Text(
        'You have an unfinished game in progress. Would you like to resume it?',
        style: SplodeTextStyles.inter(fontSize: 14, color: Colors.white70),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'New Game',
            style: SplodeTextStyles.inter(
              color: Colors.white54,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            'Resume',
            style: SplodeTextStyles.inter(
              color: SplodeColors.gold,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
