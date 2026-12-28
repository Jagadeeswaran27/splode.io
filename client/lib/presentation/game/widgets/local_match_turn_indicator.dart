import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';

/// Animated floating pill displaying the active player, bot thinking state,
/// and (in ranked VS Bot matches) the remaining 30s turn clock.
class LocalMatchTurnIndicator extends StatefulWidget {
  final PlayerConfig currentPlayerConfig;
  final DateTime? turnDeadline;

  const LocalMatchTurnIndicator({
    super.key,
    required this.currentPlayerConfig,
    this.turnDeadline,
  });

  @override
  State<LocalMatchTurnIndicator> createState() =>
      _LocalMatchTurnIndicatorState();
}

class _LocalMatchTurnIndicatorState extends State<LocalMatchTurnIndicator> {
  Timer? _clockTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _syncClock();
    _updateTicker();
  }

  @override
  void didUpdateWidget(LocalMatchTurnIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.turnDeadline != widget.turnDeadline) {
      _syncClock();
      _updateTicker();
    }
  }

  void _updateTicker() {
    _clockTimer?.cancel();
    if (widget.turnDeadline == null) {
      _clockTimer = null;
      return;
    }
    _clockTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _syncClock(),
    );
  }

  void _syncClock() {
    final deadline = widget.turnDeadline;
    if (deadline == null) {
      if (_remainingSeconds != 0 && mounted) {
        setState(() => _remainingSeconds = 0);
      }
      return;
    }
    final diffMs = deadline.difference(DateTime.now()).inMilliseconds;
    final nextSec = diffMs <= 0 ? 0 : (diffMs / 1000).ceil().clamp(0, 99);
    if (nextSec != _remainingSeconds && mounted) {
      setState(() => _remainingSeconds = nextSec);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.currentPlayerConfig;
    final color = config.color;
    final showClock = widget.turnDeadline != null && !config.isAi;
    final isUrgent = _remainingSeconds <= 5;
    final clockColor = isUrgent ? SplodeColors.danger : SplodeColors.gold;

    return SizedBox(
      height: context.isShortScreen ? 76.0 : 96.0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: color.withValues(alpha: 0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.15),
                blurRadius: 12,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (config.isAi)
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.2),
                  ),
                  child: Icon(
                    Icons.smart_toy_rounded,
                    size: 16,
                    color: color,
                  ),
                )
              else
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.6),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 14),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    config.isAi ? 'BOT THINKING...' : 'CURRENT TURN',
                    style: SplodeTextStyles.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
                      letterSpacing: 2,
                    ),
                  ),
                  Text(
                    config.name,
                    style: SplodeTextStyles.outfit(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
              if (showClock) ...[
                const SizedBox(width: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: clockColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: clockColor.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    '${_remainingSeconds}s',
                    style: SplodeTextStyles.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isUrgent ? clockColor : Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
