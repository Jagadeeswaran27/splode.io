import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Banner shown when the opponent's socket drops, with a live countdown.
class OnlineOpponentDisconnectBanner extends StatefulWidget {
  final int deadlineMs;
  final int fallbackSeconds;

  const OnlineOpponentDisconnectBanner({
    super.key,
    required this.deadlineMs,
    required this.fallbackSeconds,
  });

  @override
  State<OnlineOpponentDisconnectBanner> createState() =>
      _OnlineOpponentDisconnectBannerState();
}

class _OnlineOpponentDisconnectBannerState
    extends State<OnlineOpponentDisconnectBanner> {
  Timer? _timer;
  late int _remainingSeconds;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _computeRemaining();
    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _tick(),
    );
  }

  @override
  void didUpdateWidget(OnlineOpponentDisconnectBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadlineMs != widget.deadlineMs) {
      _tick();
    }
  }

  int _computeRemaining() {
    if (widget.deadlineMs <= 0) return widget.fallbackSeconds;
    final diffMs = widget.deadlineMs - DateTime.now().millisecondsSinceEpoch;
    return diffMs <= 0 ? 0 : (diffMs / 1000).ceil();
  }

  void _tick() {
    final next = _computeRemaining();
    if (next != _remainingSeconds && mounted) {
      setState(() => _remainingSeconds = next);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: SplodeColors.gold.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        'Opponent disconnected — ${_remainingSeconds}s to reconnect',
        textAlign: TextAlign.center,
        style: SplodeTextStyles.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: SplodeColors.goldHighlight,
        ),
      ),
    );
  }
}

/// Banner shown while the local client is automatically reconnecting mid-match.
class OnlineReconnectingBanner extends StatelessWidget {
  const OnlineReconnectingBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: SplodeColors.danger.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: SplodeColors.danger.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: Color(0xFFFDA4AF),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Connection lost — reconnecting…',
            style: SplodeTextStyles.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFFDA4AF),
            ),
          ),
        ],
      ),
    );
  }
}
