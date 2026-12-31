import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/utils/replay_playback_controller.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/match_replay_bar.dart';
import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/widgets/game_board_widget.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';
import 'package:client/presentation/online/widgets/online_replay_summary_header.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';
import 'package:client/presentation/social/widgets/add_friend_action_button.dart';

/// Read-only replay screen for a completed online multiplayer match fetched
/// from Supabase and reconstructed deterministically with [GameEngine].
class OnlineMatchReplayScreen extends ConsumerStatefulWidget {
  final OnlineHistoryMatch? match;

  const OnlineMatchReplayScreen({super.key, required this.match});

  @override
  ConsumerState<OnlineMatchReplayScreen> createState() =>
      _OnlineMatchReplayScreenState();
}

class _OnlineMatchReplayScreenState
    extends ConsumerState<OnlineMatchReplayScreen> {
  int? _viewIndex;
  late final ReplayPlaybackController _playback;

  @override
  void initState() {
    super.initState();
    _playback = ReplayPlaybackController()..addListener(_onPlaybackChanged);
  }

  void _onPlaybackChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _playback.removeListener(_onPlaybackChanged);
    _playback.dispose();
    super.dispose();
  }

  void _selectIndex(int index, int length) {
    if (length <= 0) return;
    _playback.cancel(notify: false);
    setState(() => _viewIndex = index.clamp(0, length - 1));
  }

  void _setPlaybackIndex(int index, int length) {
    if (!mounted || length <= 0) return;
    setState(() => _viewIndex = index.clamp(0, length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    if (match == null) {
      return Scaffold(
        backgroundColor: SplodeColors.background,
        appBar: const SplodeAppBar(title: 'MATCH REPLAY'),
        body: Center(
          child: Text(
            'Match data unavailable.',
            style: SplodeTextStyles.inter(color: Colors.white60),
          ),
        ),
      );
    }

    final replayAsync = ref.watch(onlineMatchReplayProvider(match));
    final currentUserId = ref.watch(currentUserProvider)?.id;
    final matchConfig = match.toMatchConfig();

    return Scaffold(
      backgroundColor: SplodeColors.background,
      appBar: SplodeAppBar(
        title: match.isCustomRoom
            ? 'ROOM REPLAY'
            : (match.isRanked ? 'RANKED REPLAY' : 'CASUAL REPLAY'),
        actions: [
          if (replayAsync.value != null)
            IconButton(
              tooltip: 'Move list',
              icon: const Icon(Icons.history_rounded, color: Colors.white),
              onPressed: () {
                final history = replayAsync.value!;
                final effectiveIndex = (_viewIndex ?? (history.length - 1))
                    .clamp(0, history.length - 1);
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => MatchReplaySheet(
                    history: history,
                    viewIndex: effectiveIndex,
                    matchConfig: matchConfig,
                    onSelectIndex: (idx) => _selectIndex(idx, history.length),
                  ),
                );
              },
            ),
        ],
      ),
      body: Stack(
        children: [
          const ConstellationBackground(),
          SafeArea(
            top: false,
            child: replayAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: SplodeColors.gold),
              ),
              error: (_, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Failed to load replay moves.',
                        style: SplodeTextStyles.inter(color: Colors.white70),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(onlineMatchReplayProvider(match)),
                        child: Text(
                          'RETRY',
                          style: SplodeTextStyles.outfit(
                            color: SplodeColors.gold,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              data: (history) => _buildReplayBody(
                match: match,
                history: history,
                currentUserId: currentUserId,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplayBody({
    required OnlineHistoryMatch match,
    required List<GameState> history,
    required String? currentUserId,
  }) {
    final safeIndex = (_viewIndex ?? (history.length - 1)).clamp(
      0,
      history.length - 1,
    );
    final viewedState = history[safeIndex];
    final boardState = _playback.displayState ?? viewedState;
    final isAtEnd = safeIndex == history.length - 1;
    final hasMoves = history.length > 1;
    final opponents = match.opponentsOf(currentUserId);
    final singleOpponent = opponents.length == 1 ? opponents.first : null;
    final speedMultiplier = ref.watch(
      settingsProvider.select((s) => s.chainSpeed.multiplier),
    );

    return Column(
      children: [
        OnlineReplaySummaryHeader(match: match, currentUserId: currentUserId),
        if (singleOpponent != null &&
            singleOpponent.userId != currentUserId &&
            !singleOpponent.isDeleted)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: AddFriendActionButton(
              targetUserId: singleOpponent.userId,
              targetName: singleOpponent.username,
              compact: true,
            ),
          ),
        if (!hasMoves)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Text(
              'No moves were recorded for this match.',
              textAlign: TextAlign.center,
              style: SplodeTextStyles.inter(fontSize: 12, color: Colors.white54),
            ),
          ),
        Expanded(
          child: GameBoardWidget(
            gameState: boardState,
            matchConfig: match.toMatchConfig(),
            animationSpeedMultiplier: speedMultiplier,
            onCellTapped: (_, _) {},
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            _playback.isAutoPlaying
                ? 'AUTO PLAYING'
                : (isAtEnd ? 'FINAL POSITION' : 'VIEWING REPLAY'),
            style: SplodeTextStyles.outfit(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.4,
              color: (isAtEnd && !_playback.isAutoPlaying)
                  ? Colors.white38
                  : SplodeColors.gold,
            ),
          ),
        ),
        MatchReplayBar(
          viewedState: viewedState,
          viewIndex: safeIndex,
          totalEntries: history.length,
          isAtLatest: isAtEnd,
          isAutoPlaying: _playback.isAutoPlaying,
          onToggleAutoPlay: hasMoves
              ? () => _playback.toggleAutoPlay(
                  history: history,
                  currentIndex: safeIndex,
                  onIndexChanged: (idx) =>
                      _setPlaybackIndex(idx, history.length),
                  scaleDuration: ref.read(settingsProvider).scaleDuration,
                )
              : null,
          onStart: () => _selectIndex(0, history.length),
          onBack: () => _selectIndex(safeIndex - 1, history.length),
          onForward: () => _playback.stepForward(
            history: history,
            currentIndex: safeIndex,
            onIndexChanged: (idx) => _setPlaybackIndex(idx, history.length),
            scaleDuration: ref.read(settingsProvider).scaleDuration,
          ),
          onLatest: () => _selectIndex(history.length - 1, history.length),
        ),
      ],
    );
  }
}
