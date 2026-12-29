import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/widgets/archive_filter_bar.dart';
import 'package:client/presentation/core/widgets/splode_date_range_dialog.dart';

/// Compact filter trigger button with an optional gold badge showing active count.
class ArchiveFilterTriggerButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onTap;
  final String? label;

  const ArchiveFilterTriggerButton({
    super.key,
    required this.activeCount,
    required this.onTap,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = activeCount > 0;
    final accent = isActive ? SplodeColors.gold : Colors.white54;

    return Tooltip(
      message: 'Filters',
      child: Material(
        color: isActive
            ? SplodeColors.gold.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            SplodeHaptics.selectionClick();
            onTap();
          },
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: label != null ? 14 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive
                    ? SplodeColors.gold.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: isActive ? SplodeColors.goldHighlight : accent,
                ),
                if (label != null) ...[
                  const SizedBox(width: 7),
                  Text(
                    label!,
                    style: SplodeTextStyles.outfit(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isActive
                          ? SplodeColors.goldHighlight
                          : Colors.white70,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
                if (isActive) ...[
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: SplodeColors.gold,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$activeCount',
                      style: SplodeTextStyles.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: SplodeColors.background,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Active filter descriptor displayed as a removable pill below the search/filter bar.
class ArchiveActiveChip {
  final String label;
  final VoidCallback onRemove;

  const ArchiveActiveChip({required this.label, required this.onRemove});
}

/// Horizontal row of active removable filter chips plus a `Clear all` link.
class ArchiveActiveChipsRow extends StatelessWidget {
  final List<ArchiveActiveChip> chips;
  final VoidCallback onClearAll;

  const ArchiveActiveChipsRow({
    super.key,
    required this.chips,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final chip in chips) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                SplodeHaptics.selectionClick();
                chip.onRemove();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: SplodeColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: SplodeColors.gold.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chip.label,
                      style: SplodeTextStyles.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: SplodeColors.goldHighlight,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: SplodeColors.goldLight,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClearAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Text(
                'Clear all',
                style: SplodeTextStyles.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared modal bottom sheet frame for Online and Bot Battle Archive filters.
class ArchiveFilterSheetShell extends StatelessWidget {
  final VoidCallback onReset;
  final VoidCallback onApply;
  final List<Widget> sections;

  const ArchiveFilterSheetShell({
    super.key,
    required this.onReset,
    required this.onApply,
    required this.sections,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'FILTERS',
                  style: SplodeTextStyles.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 2.2,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: onReset,
                  child: Text(
                    'RESET',
                    style: SplodeTextStyles.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: sections,
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                SplodeHaptics.lightImpact();
                onApply();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: SplodeColors.gold,
                foregroundColor: SplodeColors.background,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'APPLY FILTERS',
                style: SplodeTextStyles.outfit(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Labeled filter group with wrapped option pills.
class ArchiveFilterSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const ArchiveFilterSection({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: SplodeTextStyles.outfit(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.45),
              letterSpacing: 2.2,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

/// Shared Date preset + Custom Calendar Range selector section.
class ArchiveDateFilterSection extends StatelessWidget {
  final ArchiveDatePreset preset;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final void Function(ArchiveDatePreset preset, DateTime? from, DateTime? to)
  onChanged;

  const ArchiveDateFilterSection({
    super.key,
    required this.preset,
    required this.dateFrom,
    required this.dateTo,
    required this.onChanged,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initialRange = (dateFrom != null && dateTo != null)
        ? DateTimeRange(start: dateFrom!, end: dateTo!)
        : DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          );

    final picked = await showSplodeDateRangeDialog(
      context: context,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      initialRange: initialRange,
    );

    if (picked != null) {
      onChanged(ArchiveDatePreset.custom, picked.start, picked.end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customLabel = preset == ArchiveDatePreset.custom
        ? (formatArchiveDateLabel(
                preset: preset,
                customFrom: dateFrom,
                customTo: dateTo,
              ) ??
              'Custom')
        : 'Custom';

    return ArchiveFilterSection(
      title: 'DATE',
      children: [
        for (final option in ArchiveDatePreset.values)
          ArchiveFilterPill(
            label: option == ArchiveDatePreset.custom
                ? customLabel
                : option.label,
            selected: preset == option,
            onTap: () {
              if (option == ArchiveDatePreset.custom) {
                _pickCustomRange(context);
              } else {
                onChanged(option, null, null);
              }
            },
          ),
      ],
    );
  }
}
