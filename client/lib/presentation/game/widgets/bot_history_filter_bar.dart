import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/presentation/core/widgets/archive_filter_bar.dart';
import 'package:client/presentation/core/widgets/archive_filter_sheet.dart';

/// Filter trigger button + active removable chips for the Bot Battle Archive tab.
class BotHistoryFilterBar extends StatelessWidget {
  final BotHistoryFilter filter;
  final ValueChanged<BotHistoryFilter> onChanged;
  final VoidCallback onClear;

  static const _difficulties = <(String?, String)>[
    (null, 'All'),
    ('easy', 'Easy'),
    ('medium', 'Medium'),
    ('hard', 'Hard'),
    ('expert', 'Expert'),
  ];

  const BotHistoryFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    required this.onClear,
  });

  Future<void> _openFilterSheet(BuildContext context) async {
    final applied = await showModalBottomSheet<BotHistoryFilter>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _BotFilterSheet(initial: filter),
    );
    if (applied != null) {
      onChanged(applied);
    }
  }

  List<ArchiveActiveChip> _buildActiveChips() {
    final chips = <ArchiveActiveChip>[];
    if (filter.difficulty != null) {
      final label = _difficulties
          .firstWhere(
            (e) => e.$1 == filter.difficulty,
            orElse: () => (filter.difficulty, filter.difficulty!),
          )
          .$2;
      chips.add(
        ArchiveActiveChip(
          label: label,
          onRemove: () => onChanged(filter.copyWith(difficulty: () => null)),
        ),
      );
    }
    if (filter.mode != BotModeFilter.all) {
      chips.add(
        ArchiveActiveChip(
          label: filter.mode.label,
          onRemove: () => onChanged(filter.copyWith(mode: BotModeFilter.all)),
        ),
      );
    }
    if (filter.result != ArchiveResultFilter.all) {
      chips.add(
        ArchiveActiveChip(
          label: filter.result.label,
          onRemove: () => onChanged(
            filter.copyWith(result: ArchiveResultFilter.all),
          ),
        ),
      );
    }
    final dateText = filter.dateLabel;
    if (dateText != null) {
      chips.add(
        ArchiveActiveChip(
          label: dateText,
          onRemove: () => onChanged(
            filter.copyWith(
              datePreset: ArchiveDatePreset.allTime,
              dateFrom: () => null,
              dateTo: () => null,
            ),
          ),
        ),
      );
    }
    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final activeChips = _buildActiveChips();

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  filter.isActive
                      ? '${filter.activeFilterCount} filter${filter.activeFilterCount == 1 ? '' : 's'} active'
                      : 'All bot matches',
                  style: SplodeTextStyles.inter(
                    fontSize: 12.5,
                    color: Colors.white54,
                  ),
                ),
              ),
              ArchiveFilterTriggerButton(
                label: 'Filters',
                activeCount: filter.activeFilterCount,
                onTap: () => _openFilterSheet(context),
              ),
            ],
          ),
          if (activeChips.isNotEmpty) ...[
            const SizedBox(height: 10),
            ArchiveActiveChipsRow(chips: activeChips, onClearAll: onClear),
          ],
        ],
      ),
    );
  }
}

class _BotFilterSheet extends StatefulWidget {
  final BotHistoryFilter initial;

  const _BotFilterSheet({required this.initial});

  @override
  State<_BotFilterSheet> createState() => _BotFilterSheetState();
}

class _BotFilterSheetState extends State<_BotFilterSheet> {
  late BotHistoryFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return ArchiveFilterSheetShell(
      onReset: () => setState(() => _draft = const BotHistoryFilter()),
      onApply: () => Navigator.of(context).pop(_draft),
      sections: [
        ArchiveFilterSection(
          title: 'DIFFICULTY',
          children: [
            for (final (value, label) in BotHistoryFilterBar._difficulties)
              ArchiveFilterPill(
                label: label,
                selected: _draft.difficulty == value,
                onTap: () => setState(
                  () => _draft = _draft.copyWith(difficulty: () => value),
                ),
              ),
          ],
        ),
        ArchiveFilterSection(
          title: 'MODE',
          children: [
            for (final mode in BotModeFilter.values)
              ArchiveFilterPill(
                label: mode.label,
                selected: _draft.mode == mode,
                onTap: () =>
                    setState(() => _draft = _draft.copyWith(mode: mode)),
              ),
          ],
        ),
        ArchiveFilterSection(
          title: 'RESULT',
          children: [
            for (final result in const [
              ArchiveResultFilter.all,
              ArchiveResultFilter.win,
              ArchiveResultFilter.loss,
            ])
              ArchiveFilterPill(
                label: result.label,
                selected: _draft.result == result,
                accentColor: result == ArchiveResultFilter.loss
                    ? SplodeColors.defeat
                    : SplodeColors.gold,
                onTap: () =>
                    setState(() => _draft = _draft.copyWith(result: result)),
              ),
          ],
        ),
        ArchiveDateFilterSection(
          preset: _draft.datePreset,
          dateFrom: _draft.dateFrom,
          dateTo: _draft.dateTo,
          onChanged: (preset, from, to) => setState(
            () => _draft = _draft.copyWith(
              datePreset: preset,
              dateFrom: () => from,
              dateTo: () => to,
            ),
          ),
        ),
      ],
    );
  }
}
