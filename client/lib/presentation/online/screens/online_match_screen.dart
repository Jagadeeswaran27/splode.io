import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/match_replay_bar.dart';
import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/game/widgets/game_board_widget.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/match_emote_bubble.dart';
import 'package:client/presentation/online/widgets/match_emote_picker.dart';
import 'package:client/presentation/online/widgets/online_connection_banners.dart';
import 'package:client/presentation/online/widgets/online_match_over_overlay.dart';
import 'package:client/presentation/online/widgets/online_spectator_banner.dart';
import 'package:client/presentation/online/widgets/online_turn_header.dart';

/// Live real-time multiplayer match screen driven by the Go WebSocket server.
class OnlineMatchScreen extends ConsumerWidget {
  const OnlineMatchScreen({super.key});

  Future<bool> _confirmResign(BuildContext context) {
    return showSplodeConfirmDialog(
      context: context,
      title: 'Resign Match?',
      message: 'Leaving now counts as a resignation.',
      confirmLabel: 'RESIGN',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchState = ref.watch(onlineMatchProvider);
    final snapshot = matchState.snapshot;
    final boardState = matchState.effectiveBoardState;

    ref.listen<OnlineMatchState>(onlineMatchProvider, (prev, next) {
      if (next.errorMessage != null && next.errorMessage != prev?.errorMessage) {
        SplodeSnackbar.show(
          context: context,
          message: next.errorMessage!,
          type: SnackbarType.error,
        );
        ref.read(onlineMatchProvider.notifier).clearError();
      }
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        SplodeSnackbar.show(
          context: context,
          message: next.noticeMessage!,
          type: SnackbarType.info,
        );
        ref.read(onlineMatchProvider.notifier).clearNotice();
      }
    });

    if (snapshot == null || boardState == null) {
      return Scaffold(
        backgroundColor: SplodeColors.background,
        appBar: const SplodeAppBar(title: 'ONLINE MATCH'),
        body: Center(
          child: Text(
            'No active online match.',
            style: SplodeTextStyles.inter(color: Colors.white60),
          ),
        ),
      );
    }

    final isFinished = matchState.phase == OnlineMatchPhase.finished;
    final isSpectating = matchState.isSpectating;
    final canExitFreely = isFinished || isSpectating;

    return PopScope(
      canPop: canExitFreely,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          if (isFinished) {
            ref.read(onlineMatchProvider.notifier).leaveMatch();
          }
          return;
        }
        final confirmed = await _confirmResign(context);
        if (confirmed && context.mounted) {
          ref.read(onlineMatchProvider.notifier).resign();
        }
      },
      child: Scaffold(
        backgroundColor: SplodeColors.background,
        appBar: SplodeAppBar(
          title: snapshot.isCustomRoom
              ? 'ROOM • ${snapshot.roomCode}'
              : (snapshot.mode == 'ranked' ? 'RANKED MATCH' : 'CASUAL MATCH'),
          onBack: () async {
            if (canExitFreely) {
              if (isFinished) {
                ref.read(onlineMatchProvider.notifier).leaveMatch();
              }
              context.pop();
              return;
            }
            final confirmed = await _confirmResign(context);
            if (confirmed && context.mounted) {
              ref.read(onlineMatchProvider.notifier).resign();
            }
          },
          actions: [
            if (!isFinished)
              IconButton(
                tooltip: 'Emotes',
                icon: const Icon(Icons.mood_rounded, color: Colors.white),
                onPressed: () => showMatchEmoteSheet(
                  context,
                  onSelect: (emote) {
                    ref.read(onlineMatchProvider.notifier).sendEmote(emote);
                  },
                ),
              ),
            IconButton(
              tooltip: 'Match replay',
              icon: const Icon(Icons.history_rounded, color: Colors.white),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (sheetCtx) => MatchReplaySheet(
                    history: matchState.history,
                    viewIndex: matchState.effectiveViewIndex,
                    matchConfig: snapshot.toMatchConfig(),
                    onSelectIndex: (index) {
                      ref
                          .read(onlineMatchProvider.notifier)
                          .setViewIndex(index);
                    },
                  ),
                );
              },
            ),
            if (!canExitFreely)
              IconButton(
                tooltip: 'Resign',
                icon: const Icon(Icons.flag_rounded, color: Colors.white70),
                onPressed: () async {
                  final confirmed = await _confirmResign(context);
                  if (confirmed && context.mounted) {
                    ref.read(onlineMatchProvider.notifier).resign();
                  }
                },
              ),
          ],
        ),
        body: Stack(
          children: [
            const ConstellationBackground(),
            SafeArea(
              child: Column(
                children: [
                  OnlineTurnHeader(
                    snapshot: snapshot,
                    myUserId: matchState.myUserId,
                  ),
                  if (matchState.isReconnecting && !isFinished)
                    const OnlineReconnectingBanner(),
                  if (isSpectating && !isFinished)
                    const OnlineSpectatorBanner(),
                  if (matchState.opponentDisconnected && !isFinished)
                    OnlineOpponentDisconnectBanner(
                      deadlineMs: matchState.opponentDisconnectDeadlineMs,
                      fallbackSeconds: matchState.disconnectGraceSeconds,
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        GameBoardWidget(
                          gameState: boardState,
                          matchConfig: snapshot.toMatchConfig(),
                          interactivePlayerId: (!matchState.isViewingHistory &&
                                  matchState.isMyTurn &&
                                  !matchState.isAnimating)
                              ? matchState.myUserId
                              : null,
                          onCellTapped: (row, col) {
                            ref
                                .read(onlineMatchProvider.notifier)
                                .submitMove(row, col);
                          },
                        ),
                        if (matchState.activeEmote != null)
                          Builder(
                            builder: (_) {
                              final emoteEvent = matchState.activeEmote!;
                              final seatIndex = snapshot.players.indexWhere(
                                (p) => p.userId == emoteEvent.userId,
                              );
                              final senderColor = seatIndex >= 0
                                  ? snapshot.players[seatIndex].color
                                  : SplodeColors.gold;
                              return Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: MatchEmoteBubble(
                                  event: emoteEvent,
                                  accentColor: senderColor,
                                  alignLeft: seatIndex <= 0,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text(
                      matchState.isViewingHistory
                          ? 'VIEWING REPLAY'
                          : (isSpectating
                                ? 'SPECTATING'
                                : (matchState.isMyTurn
                                      ? 'YOUR TURN'
                                      : _opponentTurnLabel(snapshot))),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SplodeTextStyles.outfit(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                        color: (matchState.isMyTurn ||
                                matchState.isViewingHistory)
                            ? SplodeColors.gold
                            : (isSpectating
                                  ? SplodeColors.teal
                                  : Colors.white38),
                      ),
                    ),
                  ),
                  MatchReplayBar(
                    viewedState: boardState,
                    viewIndex: matchState.effectiveViewIndex,
                    totalEntries: matchState.history.length,
                    isAtLatest: !matchState.isViewingHistory,
                    onStart: () =>
                        ref.read(onlineMatchProvider.notifier).jumpToStart(),
                    onBack: () =>
                        ref.read(onlineMatchProvider.notifier).stepBackward(),
                    onForward: () =>
                        ref.read(onlineMatchProvider.notifier).stepForward(),
                    onLatest: () =>
                        ref.read(onlineMatchProvider.notifier).jumpToLive(),
                  ),
                ],
              ),
            ),
            if (isFinished && matchState.result != null)
              OnlineMatchOverOverlay(
                result: matchState.result!,
                myUserId: matchState.myUserId,
                opponentUserId: snapshot.isCustomRoom
                    ? null
                    : snapshot.players
                          .where((p) => p.userId != matchState.myUserId)
                          .firstOrNull
                          ?.userId,
                opponentName: snapshot.players
                    .where((p) => p.userId != matchState.myUserId)
                    .firstOrNull
                    ?.username,
                onDone: () {
                  ref.read(onlineMatchProvider.notifier).leaveMatch();
                  context.pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  String _opponentTurnLabel(OnlineMatchSnapshot snapshot) {
    if (snapshot.players.length <= 2) return "OPPONENT'S TURN";
    final activeId = snapshot.state.currentPlayer;
    final active = snapshot.players
        .where((p) => p.userId == activeId)
        .firstOrNull;
    if (active == null) return "OPPONENT'S TURN";
    return "${active.username.toUpperCase()}'S TURN";
  }
}
