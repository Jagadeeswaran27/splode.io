import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/core/utils/replay_playback_controller.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/match_replay_bar.dart';
import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/widgets/game_board_widget.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

/// Read-only replay viewer for a completed VS Bot match. Lazy-loads `moves`
/// from Supabase only when this screen opens (matching online replays).
class BotMatchReplayScreen extends ConsumerStatefulWidget {
  final BotMatchRecord? record;

  const BotMatchReplayScreen({super.key, required this.record});

  @override
  ConsumerState<BotMatchReplayScreen> createState() =>
      _BotMatchReplayScreenState();
}

class _BotMatchReplayScreenState extends ConsumerState<BotMatchReplayScreen> {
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
    final record = widget.record;
    if (record == null || !record.hasReplay) {
      return Scaffold(
        backgroundColor: SplodeColors.background,
        appBar: const SplodeAppBar(title: 'BOT REPLAY'),
        body: Stack(
          children: [
            const ConstellationBackground(),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Replay moves are not available for this match.',
                  textAlign: TextAlign.center,
                  style: SplodeTextStyles.inter(color: Colors.white60),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final replayAsync = ref.watch(botMatchReplayProvider(record));
    final matchConfig = record.toMatchConfig();

    return Scaffold(
      backgroundColor: SplodeColors.background,
      appBar: SplodeAppBar(
        title: record.isRanked ? 'RANKED BOT REPLAY' : 'BOT REPLAY',
        actions: [
          if (replayAsync.value != null && replayAsync.value!.isNotEmpty)
            IconButton(
              tooltip: 'Move list',
              icon: const Icon(Icons.history_rounded, color: Colors.white),
              onPressed: () {
                final history = replayAsync.value!;
                final safeIndex = (_viewIndex ?? (history.length - 1)).clamp(
                  0,
                  history.length - 1,
                );
                showModalBottomSheet(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => MatchReplaySheet(
                    history: history,
                    viewIndex: safeIndex,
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
                            ref.invalidate(botMatchReplayProvider(record)),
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
              data: (history) => _buildReplayBody(record, history),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplayBody(BotMatchRecord record, List<GameState> history) {
    if (history.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Replay moves are not available for this match.',
            textAlign: TextAlign.center,
            style: SplodeTextStyles.inter(color: Colors.white60),
          ),
        ),
      );
    }

    final matchConfig = record.toMatchConfig();
    final safeIndex = (_viewIndex ?? (history.length - 1)).clamp(
      0,
      history.length - 1,
    );
    final viewedState = history[safeIndex];
    final boardState = _playback.displayState ?? viewedState;
    final isAtEnd = safeIndex == history.length - 1;
    final speedMultiplier = ref.watch(
      settingsProvider.select((s) => s.chainSpeed.multiplier),
    );

    return Column(
      children: [
        _BotReplaySummaryHeader(record: record),
        Expanded(
          child: GameBoardWidget(
            gameState: boardState,
            matchConfig: matchConfig,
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
          onToggleAutoPlay: () => _playback.toggleAutoPlay(
            history: history,
            currentIndex: safeIndex,
            onIndexChanged: (idx) => _setPlaybackIndex(idx, history.length),
            scaleDuration: ref.read(settingsProvider).scaleDuration,
          ),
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

class _BotReplaySummaryHeader extends StatelessWidget {
  final BotMatchRecord record;

  const _BotReplaySummaryHeader({required this.record});

  @override
  Widget build(BuildContext context) {
    final isWin = record.result == 'win';
    final isDraw = record.result == 'draw';
    final outcomeLabel = isWin ? 'VICTORY' : (isDraw ? 'DRAW' : 'DEFEAT');
    final accent = isWin
        ? SplodeColors.gold
        : (isDraw ? Colors.white60 : SplodeColors.defeat);
    final bpText = record.bpDelta == 0
        ? null
        : '${record.bpDelta > 0 ? '+' : ''}${record.bpDelta} BP';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: SplodeColors.gold.withValues(alpha: 0.22),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'You vs ${record.displayBotName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SplodeTextStyles.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${record.boardLabel} · ${record.turnCount} '
                    '${record.turnCount == 1 ? 'move' : 'moves'} · '
                    '${record.isRanked ? 'RANKED' : 'CASUAL'}',
                    style: SplodeTextStyles.inter(
                      fontSize: 11,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    outcomeLabel,
                    style: SplodeTextStyles.outfit(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: accent,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                if (bpText != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    bpText,
                    style: SplodeTextStyles.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: record.bpDelta > 0
                          ? SplodeColors.goldHighlight
                          : SplodeColors.defeat,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
