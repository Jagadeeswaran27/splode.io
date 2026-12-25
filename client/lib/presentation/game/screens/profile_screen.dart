import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/widgets/profile_menu_tile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: const Color(0xFF111111),
      appBar: SplodeAppBar(
        title: 'PROFILE',
        actions: [
          _buildLogoutButton(context, ref),
          const SizedBox(width: 8),
        ],
      ),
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
              _buildProfileCard(context, ref),
              const SizedBox(height: 28),
              _buildMenuSection(context),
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
              SizedBox(width: 320, child: _buildProfileCard(context, ref)),
              const SizedBox(width: 24),
              Expanded(child: _buildMenuSection(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            'ACTIVITY',
            style: GoogleFonts.outfit(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.45),
              letterSpacing: 3.2,
            ),
          ),
        ),
        ProfileMenuTile(
          icon: Icons.history_rounded,
          title: 'BATTLE ARCHIVE',
          subtitle: 'Online replays & VS Bot match history',
          onTap: () => context.push('/profile/archive'),
        ),
      ],
    );
  }

  Widget _buildLogoutButton(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);
    final isGuest = profileAsync.value?.isGuest ?? false;

    return IconButton(
      icon: const Icon(Icons.logout_rounded, color: Colors.white70),
      onPressed: () async {
        if (isGuest) {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              backgroundColor: const Color(0xFF1A1A1A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
              ),
              title: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.redAccent,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Warning',
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              content: Text(
                'You are playing as a Guest. Logging out will permanently delete your progress. Are you sure you want to log out?',
                style: GoogleFonts.inter(color: Colors.white70, height: 1.5),
              ),
              actions: [
                TextButton(
                  onPressed: () => context.pop(false),
                  child: Text(
                    'CANCEL',
                    style: GoogleFonts.outfit(
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.pop(true),
                  child: Text(
                    'LOGOUT',
                    style: GoogleFonts.outfit(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          );
          if (confirm != true) return;
        }
        await ref.read(authLogicProvider).signOut();
      },
    );
  }

  Widget _buildProfileCard(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);

    return profileAsync.when(
      data: (profile) {
        if (profile == null) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: const Color(
                  0xFFD4A44C,
                ).withValues(alpha: 0.15),
                child: Icon(
                  profile.isGuest
                      ? Icons.person_outline_rounded
                      : Icons.person_rounded,
                  size: 40,
                  color: const Color(0xFFD4A44C),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                profile.username,
                style: GoogleFonts.outfit(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildStat(
                    'WINS',
                    profile.totalWins.toString(),
                    const Color(0xFFD4A44C),
                  ),
                  _buildStat(
                    'LOSSES',
                    profile.totalLosses.toString(),
                    Colors.redAccent.withValues(alpha: 0.8),
                  ),
                  _buildStat(
                    'BP',
                    profile.blastPoints.toString(),
                    Colors.blueAccent.withValues(alpha: 0.8),
                    onTap: () => _showBPInfoDialog(context),
                  ),
                ],
              ),
            ],
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFD4A44C)),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  Widget _buildStat(
    String label,
    String value,
    Color color, {
    VoidCallback? onTap,
  }) {
    Widget stat = Column(
      children: [
        Text(
          value,
          style: GoogleFonts.outfit(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white.withValues(alpha: 0.5),
                letterSpacing: 2,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ],
          ],
        ),
      ],
    );

    if (onTap != null) {
      stat = GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: stat,
      );
    }

    return stat;
  }

  void _showBPInfoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: const Color(0xFFD4A44C).withValues(alpha: 0.3),
          ),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.local_fire_department_rounded,
              color: Color(0xFFD4A44C),
            ),
            const SizedBox(width: 12),
            Text(
              'Blast Points',
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          'Blast Points (BP) are your competitive rating. Earn BP by winning matches online or against Hard and Expert bots.\n\nClimb the ranks and prove you are the ultimate Splode strategist!',
          style: GoogleFonts.inter(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'GOT IT',
              style: GoogleFonts.outfit(
                color: const Color(0xFFD4A44C),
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
