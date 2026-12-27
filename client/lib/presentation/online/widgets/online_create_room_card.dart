import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/grid_size_option.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';

/// Card for configuring and creating an unranked custom room (2–4 players).
/// Dynamically filters available grid sizes based on the selected player count.
class OnlineCreateRoomCard extends StatefulWidget {
  final bool isLoading;
  final bool isOnline;
  final void Function({
    required int maxPlayers,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) onCreate;

  const OnlineCreateRoomCard({
    super.key,
    required this.isLoading,
    required this.isOnline,
    required this.onCreate,
  });

  @override
  State<OnlineCreateRoomCard> createState() => _OnlineCreateRoomCardState();
}

class _OnlineCreateRoomCardState extends State<OnlineCreateRoomCard> {
  int _maxPlayers = 2;
  GridSizeOption _grid = GridSizeOption.medium;
  OnlineTimeControl _timeControl = OnlineTimeControl.rapid;

  List<GridSizeOption> get _availableGrids => GridSizeOption.values
      .where((option) => option.maxPlayers >= _maxPlayers)
      .toList();

  void _onPlayerCountChanged(int count) {
    setState(() {
      _maxPlayers = count;
      if (!_availableGrids.contains(_grid)) {
        _grid = _availableGrids.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final grids = _availableGrids;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: SplodeColors.surfaceElevated.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: SplodeColors.teal.withValues(alpha: 0.28),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'CREATE ROOM',
                style: SplodeTextStyles.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 2.2,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: SplodeColors.teal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: SplodeColors.teal.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  'UNRANKED',
                  style: SplodeTextStyles.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: SplodeColors.teal,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Custom rooms never affect Blast Points (BP).',
            style: SplodeTextStyles.inter(fontSize: 12, color: Colors.white54),
          ),
          const SizedBox(height: 16),
          _label('PLAYERS'),
          const SizedBox(height: 8),
          SplodeSegmentedControl<int>(
            accent: SplodeColors.teal,
            selected: _maxPlayers,
            onChanged: _onPlayerCountChanged,
            compact: true,
            enableHaptics: true,
            items: const [
              SplodeSegmentItem(value: 2, label: '2'),
              SplodeSegmentItem(value: 3, label: '3'),
              SplodeSegmentItem(value: 4, label: '4'),
            ],
          ),
          const SizedBox(height: 14),
          _label('GRID SIZE'),
          const SizedBox(height: 8),
          SplodeSegmentedControl<GridSizeOption>(
            accent: SplodeColors.teal,
            selected: _grid,
            onChanged: (g) => setState(() => _grid = g),
            compact: true,
            enableHaptics: true,
            items: grids
                .map(
                  (g) => SplodeSegmentItem(
                    value: g,
                    label: g.label,
                    subtitle: g.tag,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          _label('TURN CLOCK'),
          const SizedBox(height: 8),
          SplodeSegmentedControl<OnlineTimeControl>(
            accent: SplodeColors.teal,
            selected: _timeControl,
            onChanged: (t) => setState(() => _timeControl = t),
            compact: true,
            enableHaptics: true,
            items: OnlineTimeControl.values
                .map((t) => SplodeSegmentItem(value: t, label: t.label))
                .toList(),
          ),
          const SizedBox(height: 18),
          Opacity(
            opacity: (widget.isOnline && !widget.isLoading) ? 1.0 : 0.48,
            child: IgnorePointer(
              ignoring: !widget.isOnline || widget.isLoading,
              child: AuthButton(
                text: widget.isLoading ? 'Creating...' : 'Create Room',
                icon: const Icon(Icons.add_circle_outline_rounded),
                style: AuthButtonStyle.primary,
                isLoading: widget.isLoading,
                onPressed: () => widget.onCreate(
                  maxPlayers: _maxPlayers,
                  rows: _grid.rows,
                  cols: _grid.cols,
                  turnSeconds: _timeControl.seconds,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: SplodeTextStyles.outfit(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        color: Colors.white54,
        letterSpacing: 1.8,
      ),
    );
  }
}
