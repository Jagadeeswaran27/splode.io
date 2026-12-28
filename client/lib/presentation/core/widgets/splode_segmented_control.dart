import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Descriptor for a single segment in [SplodeSegmentedControl].
class SplodeSegmentItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final String? subtitle;

  const SplodeSegmentItem({
    required this.value,
    required this.label,
    this.icon,
    this.subtitle,
  });
}

/// Shared royal segmented control supporting optional icons, subtitles,
/// compact sizing, custom accents, and subtle haptic feedback.
class SplodeSegmentedControl<T> extends StatelessWidget {
  final List<SplodeSegmentItem<T>> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final Color accent;
  final bool compact;
  final bool enableHaptics;
  final Color? backgroundColor;
  final Color? borderColor;
  final double outerRadius;
  final double innerRadius;
  final double? fontSize;
  final double letterSpacing;
  final Color? selectedLabelColor;
  final Color? unselectedLabelColor;
  final double selectedFillAlpha;
  final double selectedBorderAlpha;

  const SplodeSegmentedControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.accent = SplodeColors.gold,
    this.compact = false,
    this.enableHaptics = false,
    this.backgroundColor,
    this.borderColor,
    this.outerRadius = 14,
    this.innerRadius = 10,
    this.fontSize,
    this.letterSpacing = 0,
    this.selectedLabelColor,
    this.unselectedLabelColor,
    this.selectedFillAlpha = 0.16,
    this.selectedBorderAlpha = 0.50,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedFontSize = fontSize ?? (compact ? 13.5 : 14.5);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(outerRadius),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            : null,
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = item.value == selected;
          final labelColor = isSelected
              ? (selectedLabelColor ?? Colors.white)
              : (unselectedLabelColor ?? Colors.white54);

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (enableHaptics) {
                  SplodeHaptics.selectionClick();
                }
                onChanged(item.value);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(
                  vertical: compact ? 8 : 10,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accent.withValues(alpha: selectedFillAlpha)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(innerRadius),
                  border: Border.all(
                    color: isSelected
                        ? accent.withValues(alpha: selectedBorderAlpha)
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: item.subtitle != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.label,
                            style: SplodeTextStyles.outfit(
                              fontSize: resolvedFontSize,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: labelColor,
                              letterSpacing: letterSpacing,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            item.subtitle!,
                            style: SplodeTextStyles.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: isSelected
                                  ? accent.withValues(alpha: 0.85)
                                  : Colors.white38,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (item.icon != null) ...[
                            Icon(
                              item.icon,
                              size: 16,
                              color: isSelected ? accent : Colors.white38,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.label,
                                style: SplodeTextStyles.outfit(
                                  fontSize: resolvedFontSize,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: labelColor,
                                  letterSpacing: letterSpacing,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
