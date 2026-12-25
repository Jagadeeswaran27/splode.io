import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/widgets/game_board_widget.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/online_connection_banners.dart';
import 'package:client/presentation/online/widgets/online_match_over_overlay.dart';
import 'package:client/presentation/online/widgets/online_replay_bar.dart';
import 'package:client/presentation/online/widgets/online_turn_header.dart';

/// Live real-time multiplayer match screen driven by the Go WebSocket server.
class OnlineMatchScreen extends ConsumerWidget {
  const OnlineMatchScreen({super.key});

  Future<bool> _confirmResign(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: Text(
          'Resign Match?',
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Leaving now counts as a resignation.',
          style: GoogleFonts.inter(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: Text(
              'CANCEL',
              style: GoogleFonts.outfit(color: Colors.white54),
            ),
          ),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text(
              'RESIGN',
              style: GoogleFonts.outfit(
                color: const Color(0xFFF43F5E),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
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
    });

    if (snapshot == null || boardState == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF111111),
        appBar: const SplodeAppBar(title: 'ONLINE MATCH'),
        body: Center(
          child: Text(
            'No active online match.',
            style: GoogleFonts.inter(color: Colors.white60),
          ),
        ),
      );
    }

    final isFinished = matchState.phase == OnlineMatchPhase.finished;

    return PopScope(
      canPop: isFinished,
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
        backgroundColor: const Color(0xFF111111),
        appBar: SplodeAppBar(
          title: snapshot.mode == 'ranked' ? 'RANKED MATCH' : 'CASUAL MATCH',
          onBack: () async {
            if (isFinished) {
              ref.read(onlineMatchProvider.notifier).leaveMatch();
              context.pop();
              return;
            }
            final confirmed = await _confirmResign(context);
            if (confirmed && context.mounted) {
              ref.read(onlineMatchProvider.notifier).resign();
            }
          },
          actions: [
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
            if (!isFinished)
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
                  if (matchState.opponentDisconnected && !isFinished)
                    OnlineOpponentDisconnectBanner(
                      deadlineMs: matchState.opponentDisconnectDeadlineMs,
                      fallbackSeconds: matchState.disconnectGraceSeconds,
                    ),
                  Expanded(
                    child: GameBoardWidget(
                      gameState: boardState,
                      matchConfig: snapshot.toMatchConfig(),
                      onCellTapped: (row, col) {
                        ref
                            .read(onlineMatchProvider.notifier)
                            .submitMove(row, col);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      matchState.isViewingHistory
                          ? 'VIEWING REPLAY'
                          : (matchState.isMyTurn
                                ? 'YOUR TURN'
                                : "OPPONENT'S TURN"),
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                        color: (matchState.isMyTurn ||
                                matchState.isViewingHistory)
                            ? const Color(0xFFD4A44C)
                            : Colors.white38,
                      ),
                    ),
                  ),
                  OnlineReplayBar(
                    viewedState: boardState,
                    viewIndex: matchState.effectiveViewIndex,
                    totalEntries: matchState.history.length,
                    isLive: !matchState.isViewingHistory,
                    onStart: () =>
                        ref.read(onlineMatchProvider.notifier).jumpToStart(),
                    onBack: () =>
                        ref.read(onlineMatchProvider.notifier).stepBackward(),
                    onForward: () =>
                        ref.read(onlineMatchProvider.notifier).stepForward(),
                    onLive: () =>
                        ref.read(onlineMatchProvider.notifier).jumpToLive(),
                  ),
                ],
              ),
            ),
            if (isFinished && matchState.result != null)
              OnlineMatchOverOverlay(
                result: matchState.result!,
                myUserId: matchState.myUserId,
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
}
