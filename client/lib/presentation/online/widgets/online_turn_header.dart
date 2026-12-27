import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/online/models/online_match_models.dart';

/// Displays both online players, whose turn it is, and the server-synced turn clock.
class OnlineTurnHeader extends StatefulWidget {
  final OnlineMatchSnapshot snapshot;
  final String? myUserId;

  const OnlineTurnHeader({
    super.key,
    required this.snapshot,
    required this.myUserId,
  });

  @override
  State<OnlineTurnHeader> createState() => _OnlineTurnHeaderState();
}

class _OnlineTurnHeaderState extends State<OnlineTurnHeader> {
  Timer? _clockTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _syncClock();
    _clockTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _syncClock(),
    );
  }

  @override
  void didUpdateWidget(OnlineTurnHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot.turnDeadlineMs != widget.snapshot.turnDeadlineMs ||
        oldWidget.snapshot.serverNowMs != widget.snapshot.serverNowMs ||
        oldWidget.snapshot.receivedAtMs != widget.snapshot.receivedAtMs) {
      _syncClock();
    }
  }

  void _syncClock() {
    final diffMs = widget.snapshot.remainingTurnMs();
    final rawSec = diffMs <= 0 ? 0 : (diffMs / 1000).ceil();
    final nextSec = rawSec.clamp(0, widget.snapshot.turnSeconds);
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
    final players = widget.snapshot.players;
    final activeId = widget.snapshot.state.currentPlayer;
    final isOver = widget.snapshot.state.isGameOver;

    if (players.length > 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            _ClockPill(seconds: _remainingSeconds),
            const SizedBox(height: 8),
            Row(
              children: [
                for (int i = 0; i < 2 && i < players.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _PlayerChip(
                      player: players[i],
                      isActive: players[i].userId == activeId && !isOver,
                      isEliminated: widget.snapshot.state
                          .isEliminated(players[i].userId),
                      isMe: players[i].userId == widget.myUserId,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (int i = 2; i < players.length; i++) ...[
                  if (i > 2) const SizedBox(width: 8),
                  Expanded(
                    child: _PlayerChip(
                      player: players[i],
                      isActive: players[i].userId == activeId && !isOver,
                      isEliminated: widget.snapshot.state
                          .isEliminated(players[i].userId),
                      isMe: players[i].userId == widget.myUserId,
                    ),
                  ),
                ],
                if (players.length == 3) const Spacer(),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (int i = 0; i < players.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(width: 8),
              _ClockPill(seconds: _remainingSeconds),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: _PlayerChip(
                player: players[i],
                isActive: players[i].userId == activeId && !isOver,
                isEliminated:
                    widget.snapshot.state.isEliminated(players[i].userId),
                isMe: players[i].userId == widget.myUserId,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlayerChip extends StatelessWidget {
  final OnlinePlayer player;
  final bool isActive;
  final bool isEliminated;
  final bool isMe;

  const _PlayerChip({
    required this.player,
    required this.isActive,
    required this.isEliminated,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveActive = isActive && !isEliminated;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: effectiveActive
            ? player.color.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: isEliminated ? 0.02 : 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: effectiveActive
              ? player.color.withValues(alpha: 0.75)
              : Colors.white.withValues(alpha: isEliminated ? 0.04 : 0.08),
          width: effectiveActive ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isEliminated
                  ? player.color.withValues(alpha: 0.3)
                  : player.color,
              boxShadow: effectiveActive
                  ? [
                      BoxShadow(
                        color: player.color.withValues(alpha: 0.65),
                        blurRadius: 8,
                      ),
                    ]
                  : const [],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isMe ? '${player.username} (You)' : player.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 13,
                    fontWeight:
                        effectiveActive ? FontWeight.w800 : FontWeight.w600,
                    color: isEliminated ? Colors.white38 : Colors.white,
                  ),
                ),
                Text(
                  isEliminated ? 'OUT' : '${player.rating} BP',
                  style: SplodeTextStyles.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isEliminated ? SplodeColors.danger : Colors.white54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClockPill extends StatelessWidget {
  final int seconds;

  const _ClockPill({required this.seconds});

  @override
  Widget build(BuildContext context) {
    final isUrgent = seconds <= 5;
    final color = isUrgent ? SplodeColors.danger : SplodeColors.gold;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '${seconds}s',
        style: SplodeTextStyles.outfit(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: isUrgent ? color : Colors.white,
        ),
      ),
    );
  }
}
