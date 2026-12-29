import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_avatar.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

/// Royal centered crest card displayed at the top of `ProfileScreen`.
///
/// Handles arbitrarily long usernames cleanly, unifies stat colors with
/// [SplodeColors], exposes Win % and copyable friend code, and provides
/// dedicated loading skeleton and retryable error states.
class ProfileHeroCard extends ConsumerWidget {
  final VoidCallback onBpTap;

  const ProfileHeroCard({super.key, required this.onBpTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);
    final rawFriendCode = ref.watch(
      socialProvider.select((s) => s.snapshot.myFriendCode.trim()),
    );
    final displayFriendCode = rawFriendCode.isNotEmpty
        ? ref.read(socialProvider).snapshot.displayFriendCode
        : '';

    return profileAsync.when(
      data: (profile) {
        if (profile == null) return const SizedBox.shrink();
        return _ProfileCrestContent(
          profile: profile,
          friendCode: displayFriendCode,
          onBpTap: onBpTap,
        );
      },
      loading: () => const _ProfileHeroSkeleton(),
      error: (_, _) => _ProfileErrorCard(
        onRetry: () => ref.invalidate(userProfileProvider),
      ),
    );
  }
}

class _ProfileCrestContent extends StatelessWidget {
  final UserProfile profile;
  final String friendCode;
  final VoidCallback onBpTap;

  const _ProfileCrestContent({
    required this.profile,
    required this.friendCode,
    required this.onBpTap,
  });

  double _usernameFontSize(String name) {
    final len = name.trim().length;
    if (len > 22) return 17.5;
    if (len > 16) return 20.0;
    return 22.5;
  }

  String _winRateLabel() {
    final total = profile.totalWins + profile.totalLosses;
    if (total <= 0) return '—';
    final pct = ((profile.totalWins / total) * 100).round();
    return '$pct%';
  }

  void _copyFriendCode(BuildContext context) {
    Clipboard.setData(ClipboardData(text: friendCode));
    SplodeHaptics.lightImpact();
    SplodeSnackbar.show(
      context: context,
      message: 'Friend code copied!',
      type: SnackbarType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = profile.username.trim().isEmpty
        ? 'Player'
        : profile.username.trim();
    final hasFriendCode = friendCode.isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.28),
          width: 1,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            SplodeColors.gold.withValues(alpha: 0.085),
            Colors.white.withValues(alpha: 0.022),
          ],
        ),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      SplodeColors.gold.withValues(alpha: 0.22),
                      SplodeColors.gold.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              SplodeAvatar(
                avatarUrl: profile.avatarUrl,
                radius: 40,
                isGuest: profile.isGuest,
                accentColor: SplodeColors.gold,
                borderColor: SplodeColors.gold.withValues(alpha: 0.55),
                borderWidth: 1.6,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              username,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: SplodeTextStyles.outfit(
                fontSize: _usernameFontSize(username),
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.2,
                letterSpacing: 0.1,
              ),
            ),
          ),
          if (hasFriendCode || profile.isGuest) ...[
            const SizedBox(height: 6),
            if (hasFriendCode)
              InkWell(
                onTap: () => _copyFriendCode(context),
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        profile.isGuest ? 'Guest · $friendCode' : friendCode,
                        style: SplodeTextStyles.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.62),
                          letterSpacing: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.copy_rounded,
                        size: 13,
                        color: SplodeColors.gold.withValues(alpha: 0.85),
                      ),
                    ],
                  ),
                ),
              )
            else
              Text(
                'Guest Account',
                style: SplodeTextStyles.inter(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.50),
                ),
              ),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.06),
                width: 0.9,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ProfileStatItem(
                    label: 'BP',
                    value: '${profile.blastPoints}',
                    color: SplodeColors.goldHighlight,
                    onTap: onBpTap,
                  ),
                ),
                const _StatDivider(),
                Expanded(
                  child: _ProfileStatItem(
                    label: 'WINS',
                    value: '${profile.totalWins}',
                    color: SplodeColors.teal,
                  ),
                ),
                const _StatDivider(),
                Expanded(
                  child: _ProfileStatItem(
                    label: 'LOSSES',
                    value: '${profile.totalLosses}',
                    color: SplodeColors.defeat,
                  ),
                ),
                const _StatDivider(),
                Expanded(
                  child: _ProfileStatItem(
                    label: 'WIN %',
                    value: _winRateLabel(),
                    color: SplodeColors.cream,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'W / L / Win % · Ranked 1v1 only',
            textAlign: TextAlign.center,
            style: SplodeTextStyles.inter(
              fontSize: 10.5,
              color: Colors.white.withValues(alpha: 0.34),
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _ProfileStatItem({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: SplodeTextStyles.outfit(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: SplodeTextStyles.inter(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.48),
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 2.5),
              Icon(
                Icons.info_outline_rounded,
                size: 11,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ],
          ],
        ),
      ],
    );

    if (onTap == null) return content;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 0.8,
      height: 28,
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

class _ProfileHeroSkeleton extends StatefulWidget {
  const _ProfileHeroSkeleton();

  @override
  State<_ProfileHeroSkeleton> createState() => _ProfileHeroSkeletonState();
}

class _ProfileHeroSkeletonState extends State<_ProfileHeroSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final bar = Colors.white.withValues(
          alpha: 0.045 + (_controller.value * 0.06),
        );
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.025),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(shape: BoxShape.circle, color: bar),
              ),
              const SizedBox(height: 16),
              Container(
                width: 140,
                height: 18,
                decoration: BoxDecoration(
                  color: bar,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 96,
                height: 11,
                decoration: BoxDecoration(
                  color: bar,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                height: 62,
                decoration: BoxDecoration(
                  color: bar,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProfileErrorCard extends StatelessWidget {
  final VoidCallback onRetry;

  const _ProfileErrorCard({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SplodeColors.defeat.withValues(alpha: 0.30)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: SplodeColors.defeat,
            size: 32,
          ),
          const SizedBox(height: 10),
          Text(
            "Couldn't load profile",
            style: SplodeTextStyles.outfit(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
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
    );
  }
}
