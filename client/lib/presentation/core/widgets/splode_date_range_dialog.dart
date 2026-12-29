import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Opens a compact, Splode-themed modal dialog for picking a single date or
/// inclusive date range (replaces Material's full-screen `showDateRangePicker`).
Future<DateTimeRange?> showSplodeDateRangeDialog({
  required BuildContext context,
  required DateTime firstDate,
  required DateTime lastDate,
  DateTimeRange? initialRange,
}) {
  return showDialog<DateTimeRange>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    builder: (_) => _SplodeDateRangeDialog(
      firstDate: DateTime(firstDate.year, firstDate.month, firstDate.day),
      lastDate: DateTime(lastDate.year, lastDate.month, lastDate.day),
      initialRange: initialRange,
    ),
  );
}

class _SplodeDateRangeDialog extends StatefulWidget {
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTimeRange? initialRange;

  const _SplodeDateRangeDialog({
    required this.firstDate,
    required this.lastDate,
    this.initialRange,
  });

  @override
  State<_SplodeDateRangeDialog> createState() => _SplodeDateRangeDialogState();
}

class _SplodeDateRangeDialogState extends State<_SplodeDateRangeDialog> {
  static const _weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  static final _monthFmt = DateFormat('MMMM yyyy');
  static final _shortDateFmt = DateFormat('MMM d');

  late DateTime _visibleMonth;
  DateTime? _start;
  DateTime? _end;

  @override
  void initState() {
    super.initState();
    final initStart = widget.initialRange?.start;
    final initEnd = widget.initialRange?.end;
    _start = initStart == null ? null : _dateOnly(initStart);
    _end = initEnd == null ? null : _dateOnly(initEnd);
    final anchor = _end ?? _start ?? widget.lastDate;
    _visibleMonth = DateTime(anchor.year, anchor.month);
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isDisabled(DateTime day) =>
      day.isBefore(widget.firstDate) || day.isAfter(widget.lastDate);

  bool get _canGoPrev => _visibleMonth.isAfter(
    DateTime(widget.firstDate.year, widget.firstDate.month),
  );

  bool get _canGoNext => _visibleMonth.isBefore(
    DateTime(widget.lastDate.year, widget.lastDate.month),
  );

  void _shiftMonth(int delta) {
    SplodeHaptics.selectionClick();
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  void _onDayTap(DateTime day) {
    if (_isDisabled(day)) return;
    SplodeHaptics.selectionClick();
    setState(() {
      if (_start == null || (_start != null && _end != null)) {
        _start = day;
        _end = null;
      } else if (day.isBefore(_start!)) {
        _end = _start;
        _start = day;
      } else {
        _end = day;
      }
    });
  }

  void _apply() {
    if (_start == null) return;
    SplodeHaptics.lightImpact();
    final end = _end ?? _start!;
    Navigator.of(context).pop(DateTimeRange(start: _start!, end: end));
  }

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final startLabel = _start != null ? _shortDateFmt.format(_start!) : 'Start';
    final endLabel = _end != null
        ? _shortDateFmt.format(_end!)
        : (_start != null ? 'End date' : 'End');

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 356),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          decoration: BoxDecoration(
            color: SplodeColors.dialogBackground,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: SplodeColors.gold.withValues(alpha: 0.28),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'DATE RANGE',
                style: SplodeTextStyles.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white.withValues(alpha: 0.45),
                  letterSpacing: 2.4,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _RangeEndpoint(label: startLabel, active: _start != null),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                  _RangeEndpoint(label: endLabel, active: _end != null),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _MonthNavButton(
                    icon: Icons.chevron_left_rounded,
                    enabled: _canGoPrev,
                    onTap: () => _shiftMonth(-1),
                  ),
                  Expanded(
                    child: Text(
                      _monthFmt.format(_visibleMonth),
                      textAlign: TextAlign.center,
                      style: SplodeTextStyles.outfit(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  _MonthNavButton(
                    icon: Icons.chevron_right_rounded,
                    enabled: _canGoNext,
                    onTap: () => _shiftMonth(1),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final wd in _weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          wd,
                          style: SplodeTextStyles.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.38),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _buildMonthGrid(
                  key: ValueKey('${_visibleMonth.year}-${_visibleMonth.month}'),
                  today: today,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'CANCEL',
                      style: SplodeTextStyles.outfit(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white54,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: _start == null ? null : _apply,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SplodeColors.gold,
                      disabledBackgroundColor: Colors.white12,
                      foregroundColor: SplodeColors.background,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'APPLY',
                      style: SplodeTextStyles.outfit(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthGrid({required Key key, required DateTime today}) {
    final firstOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    // DateTime.weekday: Mon=1..Sun=7 -> Sunday-first column index 0..6.
    final leadingEmpty = firstOfMonth.weekday % 7;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;
    final rowCount = totalCells ~/ 7;

    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int r = 0; r < rowCount; r++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                for (int c = 0; c < 7; c++)
                  Expanded(
                    child: _buildDayCell(
                      dayNum: r * 7 + c - leadingEmpty + 1,
                      daysInMonth: daysInMonth,
                      col: c,
                      today: today,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDayCell({
    required int dayNum,
    required int daysInMonth,
    required int col,
    required DateTime today,
  }) {
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 40);
    }

    final day = DateTime(_visibleMonth.year, _visibleMonth.month, dayNum);
    final disabled = _isDisabled(day);
    final isToday = _isSameDay(day, today);
    final isStart = _start != null && _isSameDay(day, _start!);
    final isEnd = _end != null && _isSameDay(day, _end!);
    final isSingleSelected = isStart && (_end == null || isEnd);
    final inRange =
        _start != null &&
        _end != null &&
        day.isAfter(_start!) &&
        day.isBefore(_end!);

    final isFirstInRow = col == 0 || dayNum == 1;
    final isLastInRow = col == 6 || dayNum == daysInMonth;
    final showBandLeft = !isSingleSelected && (inRange || isEnd) &&
        !(isEnd && isFirstInRow);
    final showBandRight = !isSingleSelected && (inRange || isStart) &&
        !(isStart && isLastInRow);
    final bandColor = SplodeColors.gold.withValues(alpha: 0.16);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: disabled ? null : () => _onDayTap(day),
      child: SizedBox(
        height: 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (showBandLeft || showBandRight)
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 34,
                      margin: inRange && isFirstInRow
                          ? const EdgeInsets.only(left: 4)
                          : null,
                      decoration: BoxDecoration(
                        color: showBandLeft ? bandColor : Colors.transparent,
                        borderRadius: inRange && isFirstInRow
                            ? const BorderRadius.horizontal(
                                left: Radius.circular(17),
                              )
                            : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 34,
                      margin: inRange && isLastInRow
                          ? const EdgeInsets.only(right: 4)
                          : null,
                      decoration: BoxDecoration(
                        color: showBandRight ? bandColor : Colors.transparent,
                        borderRadius: inRange && isLastInRow
                            ? const BorderRadius.horizontal(
                                right: Radius.circular(17),
                              )
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            if (isStart || isEnd)
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(
                    center: Alignment(-0.25, -0.3),
                    radius: 0.9,
                    colors: [SplodeColors.goldHighlight, SplodeColors.gold],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: SplodeColors.gold.withValues(alpha: 0.42),
                      blurRadius: 10,
                    ),
                  ],
                ),
              )
            else if (isToday && !disabled)
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: SplodeColors.gold.withValues(alpha: 0.55),
                    width: 1.1,
                  ),
                ),
              ),
            Text(
              '$dayNum',
              style: SplodeTextStyles.outfit(
                fontSize: 13.5,
                fontWeight: (isStart || isEnd)
                    ? FontWeight.w800
                    : (inRange || isToday ? FontWeight.w700 : FontWeight.w500),
                color: (isStart || isEnd)
                    ? SplodeColors.background
                    : disabled
                    ? Colors.white.withValues(alpha: 0.16)
                    : (inRange
                          ? SplodeColors.goldHighlight
                          : Colors.white.withValues(alpha: 0.88)),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RangeEndpoint extends StatelessWidget {
  final String label;
  final bool active;

  const _RangeEndpoint({required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? SplodeColors.gold.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? SplodeColors.gold.withValues(alpha: 0.45)
                : Colors.white.withValues(alpha: 0.08),
            width: 0.9,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SplodeTextStyles.outfit(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: active ? SplodeColors.goldHighlight : Colors.white38,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _MonthNavButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _MonthNavButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: enabled ? 0.05 : 0.02),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withValues(alpha: enabled ? 0.10 : 0.04),
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? Colors.white70 : Colors.white24,
        ),
      ),
    );
  }
}
