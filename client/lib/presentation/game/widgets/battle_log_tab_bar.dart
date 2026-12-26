import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';

enum BattleLogTab { online, bot }

/// Segmented royal amber-gold toggle between `ONLINE` and `VS BOT` battle logs.
class BattleLogTabBar extends StatelessWidget {
  final BattleLogTab selected;
  final ValueChanged<BattleLogTab> onChanged;

  const BattleLogTabBar({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SplodeSegmentedControl<BattleLogTab>(
      items: const [
        SplodeSegmentItem(value: BattleLogTab.online, label: 'ONLINE'),
        SplodeSegmentItem(value: BattleLogTab.bot, label: 'VS BOT'),
      ],
      selected: selected,
      onChanged: onChanged,
      accent: SplodeColors.gold,
      fontSize: 12,
      letterSpacing: 1.8,
      borderColor: Colors.white.withValues(alpha: 0.08),
      selectedLabelColor: SplodeColors.goldHighlight,
      selectedBorderAlpha: 0.48,
    );
  }
}
