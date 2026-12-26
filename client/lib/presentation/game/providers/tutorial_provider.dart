import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:client/domain/models/tutorial_module.dart';
import 'package:client/domain/models/tutorial_step.dart';
import 'package:client/domain/tutorial/tutorial_board_presets.dart';
import 'package:client/domain/tutorial/tutorial_scripts.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/providers/tutorial_progress_provider.dart';

export 'package:client/domain/tutorial/tutorial_scripts.dart'
    show getStepsForModule;

class TutorialState {
  final TutorialModule module;
  final int stepIndex;
  final int totalSteps;
  final bool isTutorialComplete;
  final bool isProcessingMove;
  final String? feedbackMessage;

  String get moduleId => module.id;

  const TutorialState({
    required this.module,
    required this.stepIndex,
    required this.totalSteps,
    required this.isTutorialComplete,
    this.isProcessingMove = false,
    this.feedbackMessage,
  });

  TutorialState copyWith({
    TutorialModule? module,
    int? stepIndex,
    int? totalSteps,
    bool? isTutorialComplete,
    bool? isProcessingMove,
    String? feedbackMessage,
    bool clearFeedback = false,
  }) {
    return TutorialState(
      module: module ?? this.module,
      stepIndex: stepIndex ?? this.stepIndex,
      totalSteps: totalSteps ?? this.totalSteps,
      isTutorialComplete: isTutorialComplete ?? this.isTutorialComplete,
      isProcessingMove: isProcessingMove ?? this.isProcessingMove,
      feedbackMessage: clearFeedback
          ? null
          : (feedbackMessage ?? this.feedbackMessage),
    );
  }

  TutorialStep? get currentStep {
    final steps = getStepsForModule(module.id);
    if (stepIndex >= steps.length) return null;
    final baseStep = steps[stepIndex];

    return TutorialStep(
      headline: baseStep.headline,
      message: feedbackMessage ?? baseStep.message,
      targetRow: isProcessingMove || feedbackMessage != null
          ? -1
          : baseStep.targetRow,
      targetCol: isProcessingMove || feedbackMessage != null
          ? -1
          : baseStep.targetCol,
      expectedPlayer: baseStep.expectedPlayer,
    );
  }
}

class TutorialNotifier extends StateNotifier<TutorialState> {
  final Ref _ref;
  int _sessionToken = 0;

  TutorialNotifier(this._ref)
    : super(
        const TutorialState(
          module: TutorialModule.basics,
          stepIndex: 0,
          totalSteps: 1,
          isTutorialComplete: false,
        ),
      );

  void cancelPendingMove() {
    _sessionToken++;
  }

  void loadModule(dynamic moduleOrId) {
    _sessionToken++;
    final module = moduleOrId is TutorialModule
        ? moduleOrId
        : TutorialModule.fromId(moduleOrId as String?);
    final steps = getStepsForModule(module.id);
    state = TutorialState(
      module: module,
      stepIndex: 0,
      totalSteps: steps.length,
      isTutorialComplete: false,
    );

    final gameNotifier = _ref.read(gameStateProvider.notifier);
    final baseBoard = _ref.read(gameStateProvider).cloneBoard();
    if (module == TutorialModule.capturing) {
      gameNotifier.applyPresetBoard(TutorialBoardPresets.capturing(baseBoard));
    } else if (module == TutorialModule.chainReactions) {
      gameNotifier.applyPresetBoard(
        TutorialBoardPresets.chainReaction(baseBoard),
      );
    } else if (module == TutorialModule.edgesAndCorners) {
      gameNotifier.applyPresetBoard(
        TutorialBoardPresets.edgesAndCorners(),
        resetMeta: true,
      );
    }
  }

  void setProcessing(bool processing) {
    state = state.copyWith(isProcessingMove: processing);
  }

  void setFeedback(String? message) {
    state = state.copyWith(
      feedbackMessage: message,
      clearFeedback: message == null,
    );
  }

  void advanceStep() async {
    final steps = getStepsForModule(state.moduleId);
    if (state.stepIndex >= steps.length - 1) {
      state = state.copyWith(
        isTutorialComplete: true,
        clearFeedback: true,
        isProcessingMove: false,
      );
      _ref
          .read(tutorialProgressProvider.notifier)
          .completeModule(state.module);
      return;
    }

    state = state.copyWith(
      stepIndex: state.stepIndex + 1,
      isTutorialComplete: false,
      clearFeedback: true,
      isProcessingMove: false,
    );

    final gameNotifier = _ref.read(gameStateProvider.notifier);
    if (state.module == TutorialModule.chainReactions &&
        state.stepIndex == 4) {
      gameNotifier.applyPresetBoard(
        TutorialBoardPresets.whirlpool(),
        resetMeta: true,
      );
    } else if (state.module == TutorialModule.edgesAndCorners &&
        state.stepIndex == 3) {
      gameNotifier.applyPresetBoard(
        TutorialBoardPresets.perimeterSweep(),
        resetMeta: true,
      );
    }

    _simulateOpponentTurn();
  }

  Future<void> _simulateOpponentTurn() async {
    final token = _sessionToken;
    final stepIdx = state.stepIndex;
    final steps = getStepsForModule(state.moduleId);

    bool isBotTurnActive() {
      if (!mounted || token != _sessionToken || state.stepIndex != stepIdx) {
        return false;
      }
      final current = _ref.read(gameStateProvider);
      return !current.isGameOver && current.currentPlayer == 'p2';
    }

    final scripted = TutorialBoardPresets.scriptedBotMove(
      state.moduleId,
      stepIdx,
    );
    if (scripted != null) {
      setProcessing(true);
      try {
        await Future.delayed(const Duration(milliseconds: 1000));
        if (!isBotTurnActive()) return;
        await _ref
            .read(gameStateProvider.notifier)
            .processMove(scripted.$1, scripted.$2);
      } finally {
        if (mounted && token == _sessionToken && state.stepIndex == stepIdx) {
          setProcessing(false);
        }
      }
      return;
    }

    // For basics module, random safe moves in the lower region.
    if (state.module == TutorialModule.basics &&
        stepIdx > 0 &&
        stepIdx < steps.length) {
      setProcessing(true);
      try {
        await Future.delayed(const Duration(milliseconds: 350));
        if (!isBotTurnActive()) return;

        final target = _pickSafeBasicsBotCell();
        await _ref
            .read(gameStateProvider.notifier)
            .processMove(target.$1, target.$2);
      } finally {
        if (mounted && token == _sessionToken && state.stepIndex == stepIdx) {
          setProcessing(false);
        }
      }
    }
  }

  (int, int) _pickSafeBasicsBotCell() {
    final gameState = _ref.read(gameStateProvider);
    final random = math.Random();
    for (int i = 0; i < 50; i++) {
      final r = 6 + random.nextInt(3);
      final c = random.nextInt(6);
      final cell = gameState.board[r][c];
      if ((cell.ownerId == null || cell.ownerId == 'p2') && cell.orbCount < 2) {
        return (r, c);
      }
    }
    return (8, 5);
  }

  void completeTutorial() {
    state = state.copyWith(isTutorialComplete: true);
    _ref.read(tutorialProgressProvider.notifier).completeModule(state.module);
  }

  void reset() {
    _sessionToken++;
    state = const TutorialState(
      module: TutorialModule.basics,
      stepIndex: 0,
      totalSteps: 1,
      isTutorialComplete: false,
    );
  }
}

final tutorialProvider = StateNotifierProvider<TutorialNotifier, TutorialState>(
  (ref) => TutorialNotifier(ref),
);
