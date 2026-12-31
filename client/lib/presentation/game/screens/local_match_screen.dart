import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/core/utils/replay_playback_controller.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/match_replay_bar.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/widgets/game_board_widget.dart';
import 'package:client/presentation/game/widgets/local_match_game_over_overlay.dart';
import 'package:client/presentation/game/widgets/local_match_turn_indicator.dart';
import 'package:client/presentation/game/widgets/move_history_bottom_sheet.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

/// Local Pass & Play and VS Bot match screen.
class LocalMatchScreen extends ConsumerStatefulWidget {
  const LocalMatchScreen({super.key});

  @override
  ConsumerState<LocalMatchScreen> createState() => _LocalMatchScreenState();
}

class _LocalMatchScreenState extends ConsumerState<LocalMatchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AudioController _audioController;
  late final AppLifecycleListener _lifecycleListener;
  late final ReplayPlaybackController _replayController;

  @override
  void initState() {
    super.initState();
    _audioController = ref.read(audioProvider);
    _replayController = ReplayPlaybackController()
      ..addListener(_onReplayChanged);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref.read(gameStateProvider.notifier).checkRankedTurnTimeout();
        }
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _audioController.stopMusic();
    });
  }

  void _onReplayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _replayController.removeListener(_onReplayChanged);
    _replayController.dispose();
    _lifecycleListener.dispose();
    _audioController.playMenuMusic();
    _pulseController.dispose();
    super.dispose();
  }

  Future<bool> _showExitDialog(MatchConfig matchConfig, GameState liveState) async {
    final isRankedPenalty =
        matchConfig.isRanked && liveState.turnCount > 0 && !liveState.isGameOver;
    final warningText = isRankedPenalty
        ? 'Are you sure you want to leave? This will count as a loss and you will lose 5 BP.'
        : 'Are you sure you want to leave? This match will be abandoned.';

    final shouldExit = await showSplodeConfirmDialog(
      context: context,
      title: 'Quit Match?',
      message: warningText,
      confirmLabel: 'QUIT',
      messageColor: isRankedPenalty ? SplodeColors.danger : Colors.white70,
      boldMessage: isRankedPenalty,
    );
    if (shouldExit) {
      ref.read(gameStateProvider.notifier).quitGame();
    }
    return shouldExit;
  }

  @override
  Widget build(BuildContext context) {
    final liveState = ref.watch(gameStateProvider);
    final viewedState = ref.watch(viewedGameStateProvider);
    final matchConfig = ref.watch(matchConfigProvider);
    final bpChange = ref.watch(bpChangeProvider);
    final rankedTurnDeadline = ref.watch(rankedTurnDeadlineProvider);

    PlayerConfig getPlayerConfig(String playerId) {
      return matchConfig.players.firstWhere(
        (p) => p.id == playerId,
        orElse: () => matchConfig.players.first,
      );
    }

    final canExitWithoutPrompt = liveState.isGameOver || liveState.turnCount == 0;

    return PopScope(
      canPop: canExitWithoutPrompt,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldExit = await _showExitDialog(matchConfig, liveState);
        if (shouldExit && context.mounted) {
          context.pop(result);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            backgroundColor: SplodeColors.background,
        appBar: SplodeAppBar(
          onBack: () async {
            if (canExitWithoutPrompt) {
              context.pop();
            } else {
              final shouldExit = await _showExitDialog(matchConfig, liveState);
              if (shouldExit && context.mounted) {
                context.pop();
              }
            }
          },
          actions: [
            if (!(liveState.isGameOver && viewedState.isGameOver))
              IconButton(
                icon: const Icon(Icons.history_rounded, color: Colors.white),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const MoveHistoryBottomSheet(),
                  );
                },
              ),
          ],
          titleWidget: matchConfig.isRanked
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: SplodeColors.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: SplodeColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'RANKED · ${rankedBotTurnSeconds}s',
                    style: SplodeTextStyles.outfit(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: SplodeColors.goldHighlight,
                      letterSpacing: 1.4,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        body: Stack(
          children: [
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) {
                final currentConfig = getPlayerConfig(viewedState.currentPlayer);
                return CustomPaint(
                  size: Size.infinite,
                  painter: _GameBoardBackgroundPainter(
                    pulseValue: _pulseController.value,
                    glowColor: currentConfig.color,
                  ),
                );
              },
            ),
            SafeArea(
              top: false,
              child: context.isLandscape && context.screenWidth >= 600
                  ? _buildLandscapeContent(
                      liveState,
                      viewedState,
                      matchConfig,
                      getPlayerConfig,
                      rankedTurnDeadline,
                    )
                  : _buildPortraitContent(
                      liveState,
                      viewedState,
                      matchConfig,
                      getPlayerConfig,
                      rankedTurnDeadline,
                    ),
            ),
          ],
        ),
      ),
          if (liveState.isGameOver && viewedState.isGameOver)
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: LocalMatchGameOverOverlay(
                  winnerConfig: getPlayerConfig(liveState.winner!),
                  bpChange: bpChange,
                  onPlayAgain: () {
                    _replayController.cancel(notify: false);
                    ref.read(gameStateProvider.notifier).initialize(matchConfig);
                  },
                  onReviewMatch: () {
                    _replayController.cancel(notify: false);
                    ref.read(gameStateProvider.notifier).jumpToStart();
                  },
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/menu');
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPortraitContent(
    GameState liveState,
    GameState viewedState,
    MatchConfig matchConfig,
    PlayerConfig Function(String) getPlayerConfig,
    DateTime? rankedTurnDeadline,
  ) {
    return Column(
      children: [
        AnimatedOpacity(
          duration: const Duration(milliseconds: 500),
          opacity: viewedState.isGameOver ? 0.0 : 1.0,
          child: LocalMatchTurnIndicator(
            currentPlayerConfig: getPlayerConfig(viewedState.currentPlayer),
            turnDeadline: rankedTurnDeadline,
          ),
        ),
        Expanded(child: _buildGameBoard(liveState, viewedState, matchConfig)),
        _PlaybackControls(replayController: _replayController),
      ],
    );
  }

  Widget _buildLandscapeContent(
    GameState liveState,
    GameState viewedState,
    MatchConfig matchConfig,
    PlayerConfig Function(String) getPlayerConfig,
    DateTime? rankedTurnDeadline,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        children: [
          SizedBox(
            width: 260,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 500),
                    opacity: viewedState.isGameOver ? 0.0 : 1.0,
                    child: LocalMatchTurnIndicator(
                      currentPlayerConfig: getPlayerConfig(
                        viewedState.currentPlayer,
                      ),
                      turnDeadline: rankedTurnDeadline,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _PlaybackControls(replayController: _replayController),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: _buildGameBoard(liveState, viewedState, matchConfig)),
        ],
      ),
    );
  }

  Widget _buildGameBoard(
    GameState liveState,
    GameState viewedState,
    MatchConfig matchConfig,
  ) {
    final boardState = _replayController.displayState ?? viewedState;
    final isInteractive = !_replayController.isAnimating &&
        liveState.turnCount == viewedState.turnCount &&
        !liveState.isGameOver &&
        !matchConfig.players[liveState.currentPlayerIndex].isAi;

    final speedMultiplier = ref.watch(
      settingsProvider.select((s) => s.chainSpeed.multiplier),
    );
    return GameBoardWidget(
      gameState: boardState,
      matchConfig: matchConfig,
      interactivePlayerId: isInteractive ? liveState.currentPlayer : null,
      animationSpeedMultiplier: speedMultiplier,
      onCellTapped: (row, col) {
        if (_replayController.isAnimating ||
            liveState.turnCount != viewedState.turnCount ||
            liveState.isGameOver) {
          return;
        }
        ref.read(gameStateProvider.notifier).processMove(row, col);
      },
    );
  }
}

class _GameBoardBackgroundPainter extends CustomPainter {
  final double pulseValue;
  final Color glowColor;

  _GameBoardBackgroundPainter({
    required this.pulseValue,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..style = PaintingStyle.fill;

    const double spacing = 40.0;
    for (double x = spacing / 2; x < size.width; x += spacing) {
      for (double y = spacing / 2; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.5, dotPaint);
      }
    }

    final center = Offset(size.width / 2, size.height / 2);
    final pulseRadius = size.width * (0.7 + pulseValue * 0.1);
    final opacity = 0.05 + (pulseValue * 0.08);

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          glowColor.withValues(alpha: opacity),
          glowColor.withValues(alpha: 0.0),
        ],
        stops: const [0.2, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: pulseRadius))
      ..blendMode = BlendMode.screen;

    canvas.drawRect(Offset.zero & size, glowPaint);
  }

  @override
  bool shouldRepaint(covariant _GameBoardBackgroundPainter oldDelegate) {
    return oldDelegate.pulseValue != pulseValue ||
        oldDelegate.glowColor != glowColor;
  }
}

class _PlaybackControls extends ConsumerWidget {
  final ReplayPlaybackController replayController;

  const _PlaybackControls({required this.replayController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveState = ref.watch(gameStateProvider);
    final history = ref.watch(gameHistoryProvider);
    final currentIndex = ref.watch(viewIndexProvider);
    final viewedState = ref.watch(viewedGameStateProvider);

    if (history.isEmpty) return const SizedBox.shrink();

    final isLatest = currentIndex >= history.length - 1;
    final notifier = ref.read(gameStateProvider.notifier);

    return MatchReplayBar(
      viewedState: viewedState,
      viewIndex: currentIndex,
      totalEntries: history.length,
      isAtLatest: isLatest,
      isAutoPlaying: replayController.isAutoPlaying,
      onToggleAutoPlay: (liveState.isGameOver && history.length > 1)
          ? () => replayController.toggleAutoPlay(
              history: history,
              currentIndex: currentIndex,
              onIndexChanged: (idx) =>
                  ref.read(viewIndexProvider.notifier).set(idx),
              scaleDuration: ref.read(settingsProvider).scaleDuration,
              deferFinalGameOver: true,
            )
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      onStart: () {
        replayController.cancel();
        notifier.jumpToStart();
      },
      onBack: () {
        replayController.cancel();
        notifier.stepBackward();
      },
      onForward: () {
        if (isLatest) return;
        replayController.stepForward(
          history: history,
          currentIndex: currentIndex,
          onIndexChanged: (idx) =>
              ref.read(viewIndexProvider.notifier).set(idx),
          scaleDuration: ref.read(settingsProvider).scaleDuration,
          deferFinalGameOver: true,
        );
      },
      onLatest: () {
        replayController.cancel();
        notifier.jumpToLatest();
      },
    );
  }
}
