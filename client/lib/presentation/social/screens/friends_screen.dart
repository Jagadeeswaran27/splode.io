import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/keep_alive_page.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/add_friend_tab.dart';
import 'package:client/presentation/social/widgets/friend_requests_tab.dart';
import 'package:client/presentation/social/widgets/friends_leaderboard_tab.dart';
import 'package:client/presentation/social/widgets/friends_list_tab.dart';

enum FriendsTab { friends, ranks, requests, add }

/// Friends hub with swipeable `FRIENDS`, `RANKS`, `REQUESTS`, and `ADD` tabs
/// reusing [SplodeSegmentedControl] and [KeepAlivePage].
class FriendsScreen extends ConsumerStatefulWidget {
  final FriendsTab initialTab;

  const FriendsScreen({super.key, this.initialTab = FriendsTab.friends});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  late final PageController _pageController;
  late FriendsTab _selectedTab;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _pageController = PageController(initialPage: widget.initialTab.index);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.read(socialProvider.notifier).refresh();
      },
    );
    Future.microtask(() {
      if (mounted) ref.read(socialProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(FriendsTab tab) {
    if (tab != _selectedTab) {
      setState(() => _selectedTab = tab);
    }
    if (_pageController.hasClients &&
        _pageController.page?.round() != tab.index) {
      _pageController.animateToPage(
        tab.index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onPageChanged(int index) {
    final tab = FriendsTab.values[index];
    if (tab == _selectedTab) return;
    setState(() => _selectedTab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final incomingCount = ref.watch(
      socialProvider.select((s) => s.incomingCount),
    );

    final requestsLabel = incomingCount > 0
        ? 'REQUESTS ($incomingCount)'
        : 'REQUESTS';

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'FRIENDS'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: ResponsiveContentContainer(
              maxWidth: SplodeBreakpoints.maxContentWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
                    child: SplodeSegmentedControl<FriendsTab>(
                      compact: true,
                      fontSize: 11,
                      letterSpacing: 0.7,
                      selectedLabelColor: SplodeColors.goldHighlight,
                      items: [
                        const SplodeSegmentItem(
                          value: FriendsTab.friends,
                          label: 'FRIENDS',
                        ),
                        const SplodeSegmentItem(
                          value: FriendsTab.ranks,
                          label: 'RANKS',
                        ),
                        SplodeSegmentItem(
                          value: FriendsTab.requests,
                          label: requestsLabel,
                        ),
                        const SplodeSegmentItem(
                          value: FriendsTab.add,
                          label: 'ADD',
                        ),
                      ],
                      selected: _selectedTab,
                      onChanged: _selectTab,
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const BouncingScrollPhysics(),
                      onPageChanged: _onPageChanged,
                      children: [
                        KeepAlivePage(
                          child: FriendsListTab(
                            key: const ValueKey('social_friends'),
                            onAddTap: () => _selectTab(FriendsTab.add),
                          ),
                        ),
                        KeepAlivePage(
                          child: FriendsLeaderboardTab(
                            key: const ValueKey('social_ranks'),
                            onAddTap: () => _selectTab(FriendsTab.add),
                          ),
                        ),
                        const KeepAlivePage(
                          child: FriendRequestsTab(
                            key: ValueKey('social_requests'),
                          ),
                        ),
                        const KeepAlivePage(
                          child: AddFriendTab(
                            key: ValueKey('social_add'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
