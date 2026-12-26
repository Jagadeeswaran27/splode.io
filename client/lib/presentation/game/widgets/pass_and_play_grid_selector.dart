import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/domain/models/grid_size_option.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';

/// Sleek royal segmented grid-size selector for Pass & Play setup.
class PassAndPlayGridSelector extends StatelessWidget {
  final GridSizeOption selected;
  final ValueChanged<GridSizeOption> onChanged;

  const PassAndPlayGridSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SplodeSegmentedControl<GridSizeOption>(
      items: GridSizeOption.values
          .map(
            (option) => SplodeSegmentItem(
              value: option,
              label: option.label,
              subtitle: option.subtitle,
            ),
          )
          .toList(),
      selected: selected,
      onChanged: onChanged,
      accent: SplodeColors.gold,
      backgroundColor: SplodeColors.surfaceSubtle,
      borderColor: Colors.white.withValues(alpha: 0.14),
      outerRadius: 16,
      innerRadius: 12,
      fontSize: 15,
      letterSpacing: 0.4,
      selectedLabelColor: SplodeColors.goldHighlight,
      unselectedLabelColor: Colors.white70,
    );
  }
}
