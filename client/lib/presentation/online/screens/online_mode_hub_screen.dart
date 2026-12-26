import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/core/utils/tap_debouncer.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/online/widgets/online_mode_card.dart';
import 'package:client/presentation/online/widgets/online_rating_hero.dart';

/// Hub screen for choosing an online multiplayer mode (1v1, Rooms, etc.).
class OnlineModeHubScreen extends ConsumerStatefulWidget {
  const OnlineModeHubScreen({super.key});

  @override
  ConsumerState<OnlineModeHubScreen> createState() =>
      _OnlineModeHubScreenState();
}

class _OnlineModeHubScreenState extends ConsumerState<OnlineModeHubScreen> {
  final _navDebouncer = TapDebouncer();

  void _pushOnce(String route) {
    if (!_navDebouncer.allow()) return;
    context.push(route);
  }

  void _showRoomComingSoon() {
    SplodeSnackbar.show(
      context: context,
      message: 'Private rooms are coming soon.',
      type: SnackbarType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(connectivityProvider).value ?? true;
    final profile = ref.watch(userProfileProvider).value;
    final username = profile?.username ?? 'Player';
    final blastPoints = profile?.blastPoints ?? 1200;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'ONLINE MULTIPLAYER'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: context.isShortScreen ? 8 : 16,
                ),
                child: ResponsiveContentContainer(
                  maxWidth: SplodeBreakpoints.maxMenuWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OnlineRatingHero(
                        username: username,
                        blastPoints: blastPoints,
                        isOnline: isOnline,
                      ),
                      SizedBox(height: context.isShortScreen ? 18 : 26),
                      Text(
                        'CHOOSE MODE',
                        textAlign: TextAlign.center,
                        style: SplodeTextStyles.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: SplodeColors.gold.withValues(alpha: 0.8),
                          letterSpacing: 3.0,
                        ),
                      ),
                      SizedBox(height: context.isShortScreen ? 12 : 16),
                      OnlineModeCard(
                        icon: Icons.bolt_rounded,
                        title: '1V1',
                        subtitle: 'Ranked & Casual online matchmaking',
                        onTap: () => _pushOnce('/online/1v1'),
                      ),
                      const SizedBox(height: 14),
                      OnlineModeCard(
                        icon: Icons.meeting_room_rounded,
                        title: 'ROOM',
                        subtitle: 'Create or join private friend matches',
                        badgeLabel: 'SOON',
                        isEnabled: false,
                        onTap: _showRoomComingSoon,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
