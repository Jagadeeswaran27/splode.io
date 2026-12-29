import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/archive_list_skeleton.dart';
import 'package:client/presentation/core/widgets/archive_scroll_footer.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';
import 'package:client/presentation/online/widgets/online_history_card.dart';
import 'package:client/presentation/online/widgets/online_history_filter_bar.dart';

/// Infinite-scrolling, searchable, and filterable list of online matches.
class OnlineHistoryList extends ConsumerWidget {
  final String? currentUserId;
  final EdgeInsetsGeometry padding;

  static const double _prefetchThresholdPx = 280.0;

  const OnlineHistoryList({
    super.key,
    required this.currentUserId,
    this.padding = const EdgeInsets.fromLTRB(24, 4, 24, 24),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onlineHistoryProvider);
    final notifier = ref.read(onlineHistoryProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnlineHistoryFilterBar(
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
    OnlineHistoryListState state,
    OnlineHistoryNotifier notifier,
  ) {
    if (state.isLoading && state.matches.isEmpty) {
      return ArchiveListSkeleton(padding: padding);
    }

    if (state.error != null && state.matches.isEmpty) {
      return _OnlineHistoryMessage(
        icon: state.isOffline
            ? Icons.wifi_off_rounded
            : Icons.error_outline_rounded,
        title: state.error!,
        actionLabel: 'RETRY',
        onAction: notifier.refresh,
      );
    }

    if (state.matches.isEmpty) {
      if (state.filter.isActive) {
        return _OnlineHistoryMessage(
          icon: Icons.filter_alt_off_rounded,
          title: 'NO MATCHES FOUND',
          subtitle: 'Try adjusting your search or clearing filters.',
          actionLabel: 'CLEAR FILTERS',
          onAction: notifier.clearFilters,
        );
      }
      return const _OnlineHistoryMessage(
        icon: Icons.public_rounded,
        title: 'NO ONLINE MATCHES YET',
        subtitle: 'Finish a duel or room match to build your replay archive.',
      );
    }

    final showFooter = state.isLoadingMore || state.error != null;
    final itemCount = state.matches.length + (showFooter ? 1 : 0);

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
            if (showFooter && index >= state.matches.length - 1) {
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
            if (index < state.matches.length) {
              final match = state.matches[index];
              return OnlineHistoryCard(
                match: match,
                currentUserId: currentUserId,
                onTap: () => context.push('/profile/replay', extra: match),
              );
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

class _OnlineHistoryMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _OnlineHistoryMessage({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.white.withValues(alpha: 0.14)),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: SplodeTextStyles.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.5),
                letterSpacing: 2.2,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: SplodeTextStyles.inter(
                  fontSize: 12,
                  color: Colors.white38,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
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
}
