import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';

/// Single clean card housing mode, board size, and turn clock selectors.
/// Avoids stacked boxes by separating rows with subtle hairlines.
class OnlineMatchOptionsCard extends StatelessWidget {
  final OnlineMode mode;
  final OnlineGridOption grid;
  final OnlineTimeControl timeControl;
  final ValueChanged<OnlineMode> onModeChanged;
  final ValueChanged<OnlineGridOption> onGridChanged;
  final ValueChanged<OnlineTimeControl> onTimeChanged;

  const OnlineMatchOptionsCard({
    super.key,
    required this.mode,
    required this.grid,
    required this.timeControl,
    required this.onModeChanged,
    required this.onGridChanged,
    required this.onTimeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final accent = mode == OnlineMode.ranked
        ? SplodeColors.gold
        : SplodeColors.teal;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF1B1A17).withValues(alpha: 0.52),
                  const Color(0xFF131312).withValues(alpha: 0.42),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.10),
                width: 1.2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Mode segmented toggle
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: SplodeSegmentedControl<OnlineMode>(
                    accent: accent,
                    selected: mode,
                    onChanged: onModeChanged,
                    enableHaptics: true,
                    backgroundColor: Colors.black.withValues(alpha: 0.24),
                    selectedFillAlpha: 0.18,
                    selectedBorderAlpha: 0.55,
                    items: const [
                      SplodeSegmentItem(
                        value: OnlineMode.ranked,
                        label: 'Ranked',
                        icon: Icons.emoji_events_rounded,
                      ),
                      SplodeSegmentItem(
                        value: OnlineMode.casual,
                        label: 'Casual',
                        icon: Icons.sports_esports_rounded,
                      ),
                    ],
                  ),
                ),
                _divider(),

                // Board size row
                _OptionRow<OnlineGridOption>(
                  label: 'Board',
                  accent: accent,
                  selected: grid,
                  onChanged: onGridChanged,
                  items: const [
                    SplodeSegmentItem(
                      value: OnlineGridOption.small,
                      label: '6×4',
                    ),
                    SplodeSegmentItem(
                      value: OnlineGridOption.medium,
                      label: '9×6',
                    ),
                    SplodeSegmentItem(
                      value: OnlineGridOption.large,
                      label: '12×8',
                    ),
                  ],
                ),
                _divider(),

                // Turn clock row
                _OptionRow<OnlineTimeControl>(
                  label: 'Clock',
                  accent: accent,
                  selected: timeControl,
                  onChanged: onTimeChanged,
                  items: const [
                    SplodeSegmentItem(
                      value: OnlineTimeControl.blitz,
                      label: '15s',
                    ),
                    SplodeSegmentItem(
                      value: OnlineTimeControl.rapid,
                      label: '30s',
                    ),
                    SplodeSegmentItem(
                      value: OnlineTimeControl.classic,
                      label: '60s',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider() {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      color: Colors.white.withValues(alpha: 0.06),
    );
  }
}

class _OptionRow<T> extends StatelessWidget {
  final String label;
  final Color accent;
  final T selected;
  final ValueChanged<T> onChanged;
  final List<SplodeSegmentItem<T>> items;

  const _OptionRow({
    required this.label,
    required this.accent,
    required this.selected,
    required this.onChanged,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: SplodeTextStyles.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.white54,
              ),
            ),
          ),
          Expanded(
            child: SplodeSegmentedControl<T>(
              accent: accent,
              selected: selected,
              onChanged: onChanged,
              items: items,
              compact: true,
              enableHaptics: true,
              backgroundColor: Colors.black.withValues(alpha: 0.24),
              outerRadius: 12,
              innerRadius: 9,
              selectedFillAlpha: 0.18,
              selectedBorderAlpha: 0.55,
            ),
          ),
        ],
      ),
    );
  }
}
