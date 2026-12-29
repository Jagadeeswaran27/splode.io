import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

/// Filter for online match category (`room` maps to `room_code IS NOT NULL`).
enum OnlineMatchTypeFilter {
  all(label: 'All', rpcValue: null),
  ranked(label: 'Ranked', rpcValue: 'ranked'),
  casual(label: 'Casual', rpcValue: 'casual'),
  room(label: 'Room', rpcValue: 'room');

  final String label;
  final String? rpcValue;

  const OnlineMatchTypeFilter({required this.label, required this.rpcValue});
}

/// Filter for the signed-in player's match outcome.
enum ArchiveResultFilter {
  all(label: 'All', value: null),
  win(label: 'Win', value: 'win'),
  loss(label: 'Loss', value: 'loss'),
  draw(label: 'Draw', value: 'draw');

  final String label;
  final String? value;

  const ArchiveResultFilter({required this.label, required this.value});
}

/// Filter for ranked vs casual bot matches.
enum BotModeFilter {
  all(label: 'All', isRanked: null),
  ranked(label: 'Ranked', isRanked: true),
  casual(label: 'Casual', isRanked: false);

  final String label;
  final bool? isRanked;

  const BotModeFilter({required this.label, required this.isRanked});
}

/// Date range preset shared by Online and Bot archive filter sheets.
enum ArchiveDatePreset {
  allTime(label: 'All Time'),
  today(label: 'Today'),
  last7Days(label: 'Last 7 Days'),
  last30Days(label: 'Last 30 Days'),
  custom(label: 'Custom');

  final String label;

  const ArchiveDatePreset({required this.label});
}

/// Resolves an [ArchiveDatePreset] and optional custom dates into inclusive
/// local-day bounds expressed in UTC for database queries.
({DateTime? from, DateTime? to}) resolveArchiveDateRange({
  required ArchiveDatePreset preset,
  DateTime? customFrom,
  DateTime? customTo,
  DateTime? now,
}) {
  final ref = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(ref.year, ref.month, ref.day);
  final todayEnd = DateTime(ref.year, ref.month, ref.day, 23, 59, 59, 999);

  return switch (preset) {
    ArchiveDatePreset.allTime => (from: null, to: null),
    ArchiveDatePreset.today => (from: todayStart.toUtc(), to: todayEnd.toUtc()),
    ArchiveDatePreset.last7Days => (
      from: todayStart.subtract(const Duration(days: 6)).toUtc(),
      to: todayEnd.toUtc(),
    ),
    ArchiveDatePreset.last30Days => (
      from: todayStart.subtract(const Duration(days: 29)).toUtc(),
      to: todayEnd.toUtc(),
    ),
    ArchiveDatePreset.custom => (
      from: customFrom == null
          ? null
          : DateTime(customFrom.year, customFrom.month, customFrom.day).toUtc(),
      to: customTo == null
          ? null
          : DateTime(
              customTo.year,
              customTo.month,
              customTo.day,
              23,
              59,
              59,
              999,
            ).toUtc(),
    ),
  };
}

/// Formats a compact chip label for the active date filter, or `null` for all time.
String? formatArchiveDateLabel({
  required ArchiveDatePreset preset,
  DateTime? customFrom,
  DateTime? customTo,
}) {
  switch (preset) {
    case ArchiveDatePreset.allTime:
      return null;
    case ArchiveDatePreset.today:
      return 'Today';
    case ArchiveDatePreset.last7Days:
      return 'Last 7d';
    case ArchiveDatePreset.last30Days:
      return 'Last 30d';
    case ArchiveDatePreset.custom:
      final fmt = DateFormat('MMM d');
      if (customFrom != null && customTo != null) {
        if (customFrom.year == customTo.year &&
            customFrom.month == customTo.month &&
            customFrom.day == customTo.day) {
          return fmt.format(customFrom);
        }
        return '${fmt.format(customFrom)} – ${fmt.format(customTo)}';
      }
      if (customFrom != null) return 'From ${fmt.format(customFrom)}';
      if (customTo != null) return 'Until ${fmt.format(customTo)}';
      return null;
  }
}

/// Active filter and search criteria for the Online Battle Archive tab.
class OnlineHistoryFilter extends Equatable {
  final OnlineMatchTypeFilter type;
  final ArchiveResultFilter result;
  final ArchiveDatePreset datePreset;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final String searchQuery;

  const OnlineHistoryFilter({
    this.type = OnlineMatchTypeFilter.all,
    this.result = ArchiveResultFilter.all,
    this.datePreset = ArchiveDatePreset.allTime,
    this.dateFrom,
    this.dateTo,
    this.searchQuery = '',
  });

  String get normalizedQuery => searchQuery.trim();

  String? get dateLabel => formatArchiveDateLabel(
    preset: datePreset,
    customFrom: dateFrom,
    customTo: dateTo,
  );

  bool get hasDateFilter => dateLabel != null;

  int get activeFilterCount {
    var count = 0;
    if (type != OnlineMatchTypeFilter.all) count++;
    if (result != ArchiveResultFilter.all) count++;
    if (hasDateFilter) count++;
    return count;
  }

  bool get isActive => activeFilterCount > 0 || normalizedQuery.isNotEmpty;

  ({DateTime? from, DateTime? to}) resolveDateRange({DateTime? now}) =>
      resolveArchiveDateRange(
        preset: datePreset,
        customFrom: dateFrom,
        customTo: dateTo,
        now: now,
      );

  OnlineHistoryFilter copyWith({
    OnlineMatchTypeFilter? type,
    ArchiveResultFilter? result,
    ArchiveDatePreset? datePreset,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
    String? searchQuery,
  }) {
    return OnlineHistoryFilter(
      type: type ?? this.type,
      result: result ?? this.result,
      datePreset: datePreset ?? this.datePreset,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  @override
  List<Object?> get props => [
    type,
    result,
    datePreset,
    dateFrom,
    dateTo,
    normalizedQuery,
  ];
}

/// Active filter criteria for the Bot Battle Archive tab.
class BotHistoryFilter extends Equatable {
  final String? difficulty; // 'easy', 'medium', 'hard', 'expert', or null (all)
  final ArchiveResultFilter result;
  final BotModeFilter mode;
  final ArchiveDatePreset datePreset;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  const BotHistoryFilter({
    this.difficulty,
    this.result = ArchiveResultFilter.all,
    this.mode = BotModeFilter.all,
    this.datePreset = ArchiveDatePreset.allTime,
    this.dateFrom,
    this.dateTo,
  });

  String? get dateLabel => formatArchiveDateLabel(
    preset: datePreset,
    customFrom: dateFrom,
    customTo: dateTo,
  );

  bool get hasDateFilter => dateLabel != null;

  int get activeFilterCount {
    var count = 0;
    if (difficulty != null) count++;
    if (mode != BotModeFilter.all) count++;
    if (result != ArchiveResultFilter.all) count++;
    if (hasDateFilter) count++;
    return count;
  }

  bool get isActive => activeFilterCount > 0;

  ({DateTime? from, DateTime? to}) resolveDateRange({DateTime? now}) =>
      resolveArchiveDateRange(
        preset: datePreset,
        customFrom: dateFrom,
        customTo: dateTo,
        now: now,
      );

  /// Matches unsynced local bot records with the exact same server rules.
  bool matchesFields({
    required String difficulty,
    required String result,
    required bool isRanked,
    DateTime? playedAt,
    DateTime? now,
  }) {
    if (this.difficulty != null && this.difficulty != difficulty) return false;
    if (this.result.value != null && this.result.value != result) return false;
    if (mode.isRanked != null && mode.isRanked != isRanked) return false;

    if (playedAt != null && hasDateFilter) {
      final range = resolveDateRange(now: now);
      final playedUtc = playedAt.toUtc();
      if (range.from != null && playedUtc.isBefore(range.from!)) return false;
      if (range.to != null && playedUtc.isAfter(range.to!)) return false;
    }
    return true;
  }

  BotHistoryFilter copyWith({
    String? Function()? difficulty,
    ArchiveResultFilter? result,
    BotModeFilter? mode,
    ArchiveDatePreset? datePreset,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
  }) {
    return BotHistoryFilter(
      difficulty: difficulty != null ? difficulty() : this.difficulty,
      result: result ?? this.result,
      mode: mode ?? this.mode,
      datePreset: datePreset ?? this.datePreset,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
    );
  }

  @override
  List<Object?> get props => [
    difficulty,
    result,
    mode,
    datePreset,
    dateFrom,
    dateTo,
  ];
}
