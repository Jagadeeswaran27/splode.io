import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/load_more_button.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/data/services/bot_history_service.dart';

/// Paginated list of VS Bot match outcomes styled to match [OnlineHistoryList].
class BotHistoryList extends ConsumerWidget {
  final EdgeInsetsGeometry padding;

  const BotHistoryList({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(24, 8, 24, 24),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(botMatchHistoryProvider);

    if (state.isLoading && state.records.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: SplodeColors.gold),
      );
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
                onPressed: () =>
                    ref.read(botMatchHistoryProvider.notifier).refresh(),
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
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.smart_toy_outlined,
                size: 52,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              const SizedBox(height: 14),
              Text(
                'NO BOT MATCHES YET',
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
                'Play against any AI bot to record your results.',
                textAlign: TextAlign.center,
                style: SplodeTextStyles.inter(fontSize: 12, color: Colors.white38),
              ),
            ],
          ),
        ),
      );
    }

    final showFooter = state.hasMore || state.isLoadingMore;
    final showInlineError = state.error != null && state.records.isNotEmpty;
    final itemCount =
        state.records.length + (showFooter ? 1 : 0) + (showInlineError ? 1 : 0);

    return RefreshIndicator(
      color: SplodeColors.gold,
      backgroundColor: SplodeColors.dialogBackground,
      onRefresh: () => ref.read(botMatchHistoryProvider.notifier).refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: padding,
        itemCount: itemCount,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          thickness: 0.6,
          indent: 19,
          color: Colors.white.withValues(alpha: 0.08),
        ),
        itemBuilder: (context, index) {
          if (index < state.records.length) {
            return _BotHistoryCard(record: state.records[index]);
          }

          if (showInlineError && index == state.records.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                state.error!,
                textAlign: TextAlign.center,
                style: SplodeTextStyles.inter(
                  fontSize: 12,
                  color: SplodeColors.defeat,
                ),
              ),
            );
          }

          return LoadMoreButton(
            isLoading: state.isLoadingMore,
            onPressed: () =>
                ref.read(botMatchHistoryProvider.notifier).loadMore(),
          );
        },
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

    final diffLabel = record.difficulty
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((e) => e[0].toUpperCase() + e.substring(1))
        .join(' ');
    final dateLabel = DateFormat(
      'MMM d, h:mm a',
    ).format(record.playedAt.toLocal());

    return Padding(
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
                        isWin ? 'WIN' : (isDraw ? 'DRAW' : 'LOSS'),
                        style: SplodeTextStyles.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 1.0,
                        ),
                      ),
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
                                  ' · ',
                                  style: SplodeTextStyles.inter(
                                    fontSize: 11.5,
                                    color: Colors.white.withValues(alpha: 0.48),
                                  ),
                                ),
                                Text(
                                  'BOT',
                                  style: SplodeTextStyles.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white38,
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
  }
}
