import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/game/widgets/profile_hero_card.dart';
import 'package:client/presentation/game/widgets/profile_menu_tile.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'PROFILE'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: context.isLandscape && context.screenWidth >= 600
                ? _buildLandscapeLayout(context, ref)
                : _buildPortraitLayout(context, ref),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitLayout(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: ResponsiveContentContainer(
        maxWidth: SplodeBreakpoints.maxContentWidth,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfileHeroCard(onBpTap: () => _showBPInfoDialog(context)),
              const SizedBox(height: 26),
              _buildMenuSection(context, ref),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLandscapeLayout(BuildContext context, WidgetRef ref) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: SplodeBreakpoints.maxArenaWidth,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 328,
                child: ProfileHeroCard(
                  onBpTap: () => _showBPInfoDialog(context),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(child: _buildMenuSection(context, ref)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuSection(BuildContext context, WidgetRef ref) {
    final incomingCount = ref.watch(
      socialProvider.select((s) => s.incomingCount),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('ACTIVITY'),
        ProfileMenuTile(
          icon: Icons.history_rounded,
          title: 'BATTLE ARCHIVE',
          subtitle: 'Online replays & Bot match history',
          onTap: () => context.push('/profile/archive'),
        ),
        const SizedBox(height: 12),
        ProfileMenuTile(
          icon: Icons.group_rounded,
          title: 'FRIENDS',
          subtitle: 'Manage friends, requests & friend code',
          badgeLabel: incomingCount > 0 ? '$incomingCount NEW' : null,
          onTap: () => context.push('/profile/friends'),
        ),
        const SizedBox(height: 24),
        const _SectionLabel('PREFERENCES'),
        ProfileMenuTile(
          icon: Icons.tune_rounded,
          title: 'SETTINGS',
          subtitle: 'Audio, gameplay feel, social & account',
          onTap: () => context.push('/profile/settings'),
        ),
      ],
    );
  }

  void _showBPInfoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => SplodeDialog(
        title: 'Blast Points',
        icon: Icons.local_fire_department_rounded,
        iconColor: SplodeColors.gold,
        borderColor: SplodeColors.gold.withValues(alpha: 0.3),
        content: Text(
          'Blast Points (BP) are your competitive rating. Earn BP from Ranked 1v1 online matches, Ranked Hard/Expert bots, and Academy bounties.\n\nWins, Losses, and Win % count Ranked 1v1 online matches only.',
          style: SplodeTextStyles.inter(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'GOT IT',
              style: SplodeTextStyles.outfit(
                color: SplodeColors.gold,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12),
      child: Text(
        text,
        style: SplodeTextStyles.outfit(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: 0.45),
          letterSpacing: 3.0,
        ),
      ),
    );
  }
}
