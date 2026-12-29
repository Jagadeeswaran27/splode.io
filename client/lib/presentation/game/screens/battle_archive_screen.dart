import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/widgets/battle_log_tab_bar.dart';
import 'package:client/presentation/game/widgets/bot_archive_info_dialog.dart';
import 'package:client/presentation/game/widgets/bot_history_list.dart';
import 'package:client/presentation/online/widgets/online_history_list.dart';

/// Dedicated screen displaying both Online multiplayer replays and Bot
/// match history under a sleek royal segmented toggle.
///
/// Tabs stay mounted inside an [IndexedStack] (with Bot lazy-loaded on first
/// visit) so switching tabs never re-fetches or loses scroll position, while
/// leaving the screen disposes both autoDispose providers so reopening fetches
/// fresh data.
class BattleArchiveScreen extends ConsumerStatefulWidget {
  const BattleArchiveScreen({super.key});

  @override
  ConsumerState<BattleArchiveScreen> createState() =>
      _BattleArchiveScreenState();
}

class _BattleArchiveScreenState extends ConsumerState<BattleArchiveScreen> {
  BattleLogTab _selectedTab = BattleLogTab.online;
  bool _botTabOpened = false;

  void _selectTab(BattleLogTab tab) {
    if (tab == _selectedTab) return;
    setState(() {
      _selectedTab = tab;
      if (tab == BattleLogTab.bot) {
        _botTabOpened = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(currentUserProvider)?.id;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: SplodeAppBar(
        title: 'BATTLE ARCHIVE',
        actions: [
          if (_selectedTab == BattleLogTab.bot)
            IconButton(
              tooltip: 'What gets saved',
              icon: const Icon(
                Icons.info_outline_rounded,
                color: Colors.white70,
              ),
              onPressed: () => showBotArchiveInfoDialog(context),
            ),
        ],
      ),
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
                    child: BattleLogTabBar(
                      selected: _selectedTab,
                      onChanged: _selectTab,
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _selectedTab == BattleLogTab.online ? 0 : 1,
                      children: [
                        OnlineHistoryList(
                          key: const ValueKey('archive_online'),
                          currentUserId: currentUserId,
                          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        ),
                        if (_botTabOpened)
                          const BotHistoryList(
                            key: ValueKey('archive_bot'),
                            padding: EdgeInsets.fromLTRB(24, 4, 24, 24),
                          )
                        else
                          const SizedBox.shrink(),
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
