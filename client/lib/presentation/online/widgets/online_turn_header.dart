import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/widgets/online_player_chip.dart';
import 'package:client/presentation/online/widgets/online_players_popover.dart';

/// Displays online players, whose turn it is, and the server-synced turn clock.
///
/// For 3–4 player rooms, renders a single compact active-player pill (keeping
/// the game board full-size) that opens a floating 2×2 roster popover on tap.
class OnlineTurnHeader extends StatefulWidget {
  final OnlineMatchSnapshot snapshot;
  final String? myUserId;
  final GameState? displayState;

  const OnlineTurnHeader({
    super.key,
    required this.snapshot,
    required this.myUserId,
    this.displayState,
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
    final visualState = widget.displayState ?? widget.snapshot.state;
    final activeId = visualState.currentPlayer;
    final isOver = visualState.isGameOver;

    if (players.length > 2) {
      final activePlayer = players
              .where((p) => p.userId == activeId)
              .firstOrNull ??
          players.first;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Row(
          children: [
            Expanded(
              child: _ActivePlayerDropdownPill(
                activePlayer: activePlayer,
                players: players,
                eliminatedIds: visualState.eliminatedPlayers,
                isMe: activePlayer.userId == widget.myUserId,
                onTap: () => showOnlinePlayersPopover(context),
              ),
            ),
            const SizedBox(width: 8),
            _ClockPill(seconds: _remainingSeconds, compact: true),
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
              child: OnlinePlayerChip(
                player: players[i],
                isActive: players[i].userId == activeId && !isOver,
                isEliminated: visualState.isEliminated(players[i].userId),
                isMe: players[i].userId == widget.myUserId,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivePlayerDropdownPill extends StatelessWidget {
  final OnlinePlayer activePlayer;
  final List<OnlinePlayer> players;
  final List<String> eliminatedIds;
  final bool isMe;
  final VoidCallback onTap;

  const _ActivePlayerDropdownPill({
    required this.activePlayer,
    required this.players,
    required this.eliminatedIds,
    required this.isMe,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final visible = players.take(4).toList(growable: false);
    final dotsWidth = 8.0 + ((visible.length - 1) * 6.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        splashColor: activePlayer.color.withValues(alpha: 0.16),
        highlightColor: activePlayer.color.withValues(alpha: 0.08),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: activePlayer.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: activePlayer.color.withValues(alpha: 0.78),
              width: 1.3,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activePlayer.color,
                  boxShadow: [
                    BoxShadow(
                      color: activePlayer.color.withValues(alpha: 0.7),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isMe
                      ? '${activePlayer.username} (You)'
                      : activePlayer.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: dotsWidth,
                height: 10,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    for (int i = 0; i < visible.length; i++)
                      Positioned(
                        left: i * 6.0,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: eliminatedIds.contains(visible[i].userId)
                                ? visible[i].color.withValues(alpha: 0.25)
                                : visible[i].color,
                            border: Border.all(
                              color: SplodeColors.background,
                              width: 1.0,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClockPill extends StatelessWidget {
  final int seconds;
  final bool compact;

  const _ClockPill({required this.seconds, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final isUrgent = seconds <= 5;
    final color = isUrgent ? SplodeColors.danger : SplodeColors.gold;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: compact ? 7 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '${seconds}s',
        style: SplodeTextStyles.outfit(
          fontSize: compact ? 13 : 14,
          fontWeight: FontWeight.w800,
          color: isUrgent ? color : Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
