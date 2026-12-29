import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/presentation/core/widgets/archive_filter_bar.dart';
import 'package:client/presentation/core/widgets/archive_filter_sheet.dart';

/// Search bar + Filter sheet trigger + active removable chips for Online tab.
class OnlineHistoryFilterBar extends StatelessWidget {
  final OnlineHistoryFilter filter;
  final ValueChanged<OnlineHistoryFilter> onChanged;
  final VoidCallback onClear;

  const OnlineHistoryFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    required this.onClear,
  });

  Future<void> _openFilterSheet(BuildContext context) async {
    final applied = await showModalBottomSheet<OnlineHistoryFilter>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _OnlineFilterSheet(initial: filter),
    );
    if (applied != null) {
      onChanged(applied);
    }
  }

  List<ArchiveActiveChip> _buildActiveChips() {
    final chips = <ArchiveActiveChip>[];
    if (filter.type != OnlineMatchTypeFilter.all) {
      chips.add(
        ArchiveActiveChip(
          label: filter.type.label,
          onRemove: () => onChanged(
            filter.copyWith(type: OnlineMatchTypeFilter.all),
          ),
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
                child: ArchiveSearchField(
                  initialQuery: filter.searchQuery,
                  hintText: 'Search opponent or room code',
                  onChanged: (q) => onChanged(filter.copyWith(searchQuery: q)),
                ),
              ),
              const SizedBox(width: 10),
              ArchiveFilterTriggerButton(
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

class _OnlineFilterSheet extends StatefulWidget {
  final OnlineHistoryFilter initial;

  const _OnlineFilterSheet({required this.initial});

  @override
  State<_OnlineFilterSheet> createState() => _OnlineFilterSheetState();
}

class _OnlineFilterSheetState extends State<_OnlineFilterSheet> {
  late OnlineHistoryFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return ArchiveFilterSheetShell(
      onReset: () => setState(
        () => _draft = OnlineHistoryFilter(searchQuery: _draft.searchQuery),
      ),
      onApply: () => Navigator.of(context).pop(_draft),
      sections: [
        ArchiveFilterSection(
          title: 'MATCH TYPE',
          children: [
            for (final type in OnlineMatchTypeFilter.values)
              ArchiveFilterPill(
                label: type.label,
                selected: _draft.type == type,
                onTap: () => setState(() => _draft = _draft.copyWith(type: type)),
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
