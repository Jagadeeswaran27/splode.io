import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/presentation/core/widgets/archive_list_skeleton.dart';
import 'package:client/presentation/core/widgets/archive_scroll_footer.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/widgets/bot_history_filter_bar.dart';

/// Infinite-scrolling, filterable list of Bot match outcomes.
class BotHistoryList extends ConsumerWidget {
  final EdgeInsetsGeometry padding;

  static const double _prefetchThresholdPx = 280.0;

  const BotHistoryList({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(24, 4, 24, 24),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(botMatchHistoryProvider);
    final notifier = ref.read(botMatchHistoryProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BotHistoryFilterBar(
          filter: state.filter,
          onChanged: notifier.setFilter,
          onClear: notifier.clearFilters,
        ),
        Expanded(child: _buildBody(context, state, notifier)),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    BotHistoryListState state,
    BotHistoryNotifier notifier,
  ) {
    if (state.isLoading && state.records.isEmpty) {
      return ArchiveListSkeleton(padding: padding);
    }

    if (state.error != null && state.records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 52,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 14),
              Text(
                state.error!,
                textAlign: TextAlign.center,
                style: SplodeTextStyles.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.5),
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: notifier.refresh,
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
      );
    }

    if (state.records.isEmpty) {
      final filtered = state.filter.isActive;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                filtered
                    ? Icons.filter_alt_off_rounded
                    : Icons.smart_toy_outlined,
                size: 52,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 14),
              Text(
                filtered ? 'NO MATCHES FOUND' : 'NO BOT MATCHES YET',
                textAlign: TextAlign.center,
                style: SplodeTextStyles.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.5),
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                filtered
                    ? 'Try adjusting or clearing your filters.'
                    : 'Play against any AI bot to record your results.',
                textAlign: TextAlign.center,
                style: SplodeTextStyles.inter(
                  fontSize: 12,
                  color: Colors.white38,
                ),
              ),
              if (filtered) ...[
                const SizedBox(height: 16),
                TextButton(
                  onPressed: notifier.clearFilters,
                  child: Text(
                    'CLEAR FILTERS',
                    style: SplodeTextStyles.outfit(
                      color: SplodeColors.gold,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final showFooter = state.isLoadingMore || state.error != null;
    final itemCount = state.records.length + (showFooter ? 1 : 0);

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.maxScrollExtent > 0 &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - _prefetchThresholdPx &&
            state.hasMore &&
            !state.isLoadingMore &&
            state.error == null) {
          notifier.loadMore();
        }
        return false;
      },
      child: RefreshIndicator(
        color: SplodeColors.gold,
        backgroundColor: SplodeColors.dialogBackground,
        onRefresh: notifier.refresh,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: padding,
          itemCount: itemCount,
          separatorBuilder: (context, index) {
            if (showFooter && index >= state.records.length - 1) {
              return const SizedBox.shrink();
            }
            return Divider(
              height: 1,
              thickness: 0.6,
              indent: 19,
              color: Colors.white.withValues(alpha: 0.08),
            );
          },
          itemBuilder: (context, index) {
            if (index < state.records.length) {
              return _BotHistoryCard(record: state.records[index]);
            }
            return ArchiveScrollFooter(
              isLoadingMore: state.isLoadingMore,
              error: state.error,
              onRetry: notifier.loadMore,
            );
          },
        ),
      ),
    );
  }
}

class _BotHistoryCard extends StatelessWidget {
  final BotMatchRecord record;

  const _BotHistoryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final isWin = record.result == 'win';
    final isDraw = record.result == 'draw';
    final accent = isWin
        ? SplodeColors.gold
        : (isDraw ? Colors.white54 : SplodeColors.defeat);
    final outcomeLabel = isWin ? 'Victory' : (isDraw ? 'Draw' : 'Defeat');

    final diffLabel = record.formattedDifficulty;
    final dateLabel = DateFormat(
      'MMM d, h:mm a',
    ).format(record.playedAt.toLocal());
    final canReplay = record.hasReplay;
    final moveLabel = record.turnCount == 1
        ? '1 move'
        : '${record.turnCount} moves';
    final badgeText = record.bpDelta != 0
        ? '${record.bpDelta > 0 ? '+' : ''}${record.bpDelta} BP'
        : (isWin ? 'WIN' : (isDraw ? 'DRAW' : 'LOSS'));
    final badgeColor = record.bpDelta > 0
        ? SplodeColors.goldHighlight
        : (record.bpDelta < 0 ? SplodeColors.defeat : accent);

    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    accent.withValues(alpha: 0.35),
                    accent,
                    accent.withValues(alpha: 0.35),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.smart_toy_outlined,
                        size: 14,
                        color: Colors.white38,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'vs $diffLabel Bot',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SplodeTextStyles.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        badgeText,
                        style: SplodeTextStyles.outfit(
                          fontSize: record.bpDelta != 0 ? 14 : 12,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                          letterSpacing: record.bpDelta != 0 ? 0 : 1.0,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (canReplay) ...[
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: Colors.white24,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  outcomeLabel,
                                  style: SplodeTextStyles.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: accent.withValues(alpha: 0.92),
                                  ),
                                ),
                                Text(
                                  canReplay
                                      ? ' · ${record.boardLabel} · $moveLabel · '
                                      : ' · ',
                                  style: SplodeTextStyles.inter(
                                    fontSize: 11.5,
                                    color: Colors.white.withValues(alpha: 0.48),
                                  ),
                                ),
                                Text(
                                  canReplay
                                      ? (record.isRanked ? 'RANKED' : 'CASUAL')
                                      : 'BOT',
                                  style: SplodeTextStyles.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: canReplay && record.isRanked
                                        ? SplodeColors.gold.withValues(
                                            alpha: 0.78,
                                          )
                                        : Colors.white38,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        dateLabel,
                        style: SplodeTextStyles.inter(
                          fontSize: 11,
                          color: Colors.white38,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (!canReplay) return rowContent;

    return InkWell(
      onTap: () => context.push('/profile/bot_replay', extra: record),
      borderRadius: BorderRadius.circular(12),
      splashColor: accent.withValues(alpha: 0.10),
      highlightColor: accent.withValues(alpha: 0.05),
      child: rowContent,
    );
  }
}
