import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';

/// Shows Transfer Account for guests (UI preview) or Google link status otherwise.
class SettingsAccountSection extends ConsumerWidget {
  const SettingsAccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final profile = ref.watch(userProfileProvider).value;
    final isGuest = profile?.isGuest ?? user?.isAnonymous ?? false;

    if (isGuest) {
      return SettingsSectionCard(
        title: 'ACCOUNT TRANSFER',
        accentColor: SplodeColors.gold,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: SplodeColors.gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: SplodeColors.gold.withValues(alpha: 0.42),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.swap_horiz_rounded,
                    color: SplodeColors.goldHighlight,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Save your progress',
                        style: SplodeTextStyles.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'You are playing as a Guest on this device. Link Google to keep your BP and match history safe.',
                        style: SplodeTextStyles.inter(
                          fontSize: 12,
                          color: Colors.white60,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  SplodeHaptics.lightImpact();
                  _showTransferPreviewDialog(context);
                },
                icon: const Icon(
                  Icons.shield_outlined,
                  size: 17,
                  color: SplodeColors.goldHighlight,
                ),
                label: Text(
                  'TRANSFER ACCOUNT',
                  style: SplodeTextStyles.outfit(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: SplodeColors.goldHighlight,
                    letterSpacing: 1.2,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  backgroundColor: SplodeColors.gold.withValues(alpha: 0.12),
                  side: BorderSide(
                    color: SplodeColors.gold.withValues(alpha: 0.50),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final email = (user?.email?.isNotEmpty ?? false) ? user!.email! : null;

    return SettingsSectionCard(
      title: 'CONNECTED SOCIAL',
      child: SettingsRow(
        icon: Icons.g_mobiledata_rounded,
        title: 'Google',
        subtitle: email ?? 'Account linked via Google',
        accentColor: SplodeColors.teal,
        trailing: const Icon(
          Icons.check_circle_rounded,
          color: SplodeColors.teal,
          size: 20,
        ),
      ),
    );
  }

  void _showTransferPreviewDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => SplodeDialog(
        title: 'Account Transfer',
        icon: Icons.swap_horiz_rounded,
        iconColor: SplodeColors.goldHighlight,
        borderColor: SplodeColors.gold.withValues(alpha: 0.35),
        content: Text(
          'Linking a Guest session to Google is coming soon.\n\nUntil then, avoid logging out on this device so your Blast Points, friends, and replay history stay intact.',
          style: SplodeTextStyles.inter(
            fontSize: 13.5,
            color: Colors.white70,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              'GOT IT',
              style: SplodeTextStyles.outfit(
                color: SplodeColors.gold,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
