import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Compact footer for infinite-scrolling Battle Archive lists.
class ArchiveScrollFooter extends StatelessWidget {
  final bool isLoadingMore;
  final String? error;
  final VoidCallback onRetry;

  const ArchiveScrollFooter({
    super.key,
    required this.isLoadingMore,
    this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error!,
              textAlign: TextAlign.center,
              style: SplodeTextStyles.inter(
                fontSize: 12,
                color: SplodeColors.defeat,
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: onRetry,
              child: Text(
                'RETRY',
                style: SplodeTextStyles.outfit(
                  fontSize: 12,
                  color: SplodeColors.gold,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!isLoadingMore) return const SizedBox.shrink();

    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: SplodeColors.gold,
          ),
        ),
      ),
    );
  }
}
