import 'dart:ui';

import 'package:flutter/services.dart';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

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
        ? const Color(0xFFD4A44C)
        : const Color(0xFF14B8A6);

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
                  child: _SegmentedRow<OnlineMode>(
                    accent: accent,
                    selected: mode,
                    onChanged: onModeChanged,
                    items: const [
                      _SegItem(
                        value: OnlineMode.ranked,
                        label: 'Ranked',
                        icon: Icons.emoji_events_rounded,
                      ),
                      _SegItem(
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
                    _SegItem(value: OnlineGridOption.small, label: '6×4'),
                    _SegItem(value: OnlineGridOption.medium, label: '9×6'),
                    _SegItem(value: OnlineGridOption.large, label: '12×8'),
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
                    _SegItem(value: OnlineTimeControl.blitz, label: '15s'),
                    _SegItem(value: OnlineTimeControl.rapid, label: '30s'),
                    _SegItem(value: OnlineTimeControl.classic, label: '60s'),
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

class _SegItem<T> {
  final T value;
  final String label;
  final IconData? icon;

  const _SegItem({required this.value, required this.label, this.icon});
}

class _OptionRow<T> extends StatelessWidget {
  final String label;
  final Color accent;
  final T selected;
  final ValueChanged<T> onChanged;
  final List<_SegItem<T>> items;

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
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.white54,
              ),
            ),
          ),
          Expanded(
            child: _SegmentedRow<T>(
              accent: accent,
              selected: selected,
              onChanged: onChanged,
              items: items,
              compact: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedRow<T> extends StatelessWidget {
  final Color accent;
  final T selected;
  final ValueChanged<T> onChanged;
  final List<_SegItem<T>> items;
  final bool compact;

  const _SegmentedRow({
    required this.accent,
    required this.selected,
    required this.onChanged,
    required this.items,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = item.value == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(item.value);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(
                  vertical: compact ? 8 : 10,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accent.withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(compact ? 9 : 10),
                  border: isSelected
                      ? Border.all(
                          color: accent.withValues(alpha: 0.55),
                          width: 1,
                        )
                      : Border.all(color: Colors.transparent, width: 1),
                ),
                child: Row(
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
                          style: GoogleFonts.outfit(
                            fontSize: compact ? 13.5 : 14.5,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? Colors.white : Colors.white54,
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
