import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/match_emote.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Opens the 4×2 quick emote picker sheet for live online matches.
Future<void> showMatchEmoteSheet(
  BuildContext context, {
  required void Function(MatchEmote emote) onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => MatchEmoteSheet(
      onSelect: (emote) {
        SplodeHaptics.selectionClick();
        Navigator.of(sheetCtx).pop();
        onSelect(emote);
      },
    ),
  );
}

class MatchEmoteSheet extends StatelessWidget {
  final void Function(MatchEmote emote) onSelect;

  const MatchEmoteSheet({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SplodeColors.gold.withValues(alpha: 0.28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'REACTIONS',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: SplodeColors.gold,
                letterSpacing: 2.2,
              ),
            ),
            const SizedBox(height: 14),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.92,
              children: [
                for (final emote in MatchEmote.values)
                  _EmoteTile(emote: emote, onTap: () => onSelect(emote)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmoteTile extends StatelessWidget {
  final MatchEmote emote;
  final VoidCallback onTap;

  const _EmoteTile({required this.emote, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: SplodeColors.gold.withValues(alpha: 0.16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emote.emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  emote.label,
                  maxLines: 1,
                  style: SplodeTextStyles.outfit(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
