import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/add_friend_tab.dart';
import 'package:client/presentation/social/widgets/friend_requests_tab.dart';
import 'package:client/presentation/social/widgets/friends_list_tab.dart';

enum FriendsTab { friends, requests, add }

/// Friends hub with `FRIENDS`, `REQUESTS`, and `ADD` tabs reusing
/// [SplodeSegmentedControl].
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  FriendsTab _selectedTab = FriendsTab.friends;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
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
    super.dispose();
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
                      fontSize: 12,
                      letterSpacing: 1.0,
                      selectedLabelColor: SplodeColors.goldHighlight,
                      items: [
                        const SplodeSegmentItem(
                          value: FriendsTab.friends,
                          label: 'FRIENDS',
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
                      onChanged: (tab) => setState(() => _selectedTab = tab),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: switch (_selectedTab) {
                        FriendsTab.friends => FriendsListTab(
                          key: const ValueKey('social_friends'),
                          onAddTap: () =>
                              setState(() => _selectedTab = FriendsTab.add),
                        ),
                        FriendsTab.requests => const FriendRequestsTab(
                          key: ValueKey('social_requests'),
                        ),
                        FriendsTab.add => const AddFriendTab(
                          key: ValueKey('social_add'),
                        ),
                      },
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
