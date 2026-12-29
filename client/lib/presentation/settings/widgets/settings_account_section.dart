import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/auth/screens/auth_screen.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';

/// Shows Transfer Account for guests (in-place Google link) or Google link status.
class SettingsAccountSection extends ConsumerStatefulWidget {
  const SettingsAccountSection({super.key});

  @override
  ConsumerState<SettingsAccountSection> createState() =>
      _SettingsAccountSectionState();
}

class _SettingsAccountSectionState
    extends ConsumerState<SettingsAccountSection> {
  bool _isLinking = false;

  Future<void> _handleTransferAccount() async {
    if (_isLinking) return;
    SplodeHaptics.lightImpact();
    setState(() => _isLinking = true);

    try {
      final outcome = await ref
          .read(authLogicProvider)
          .linkGuestWithGoogle(webClientId: EnvConfig.googleWebClientId);

      if (!mounted) return;
      if (outcome == GoogleLinkOutcome.canceled) {
        return;
      }

      ref.invalidate(userProfileProvider);
      SplodeSnackbar.show(
        context: context,
        message: 'Account linked to Google!',
        type: SnackbarType.success,
      );
    } on GoogleAccountAlreadyLinkedException {
      if (mounted) {
        _showAlreadyLinkedDialog();
      }
    } catch (e) {
      if (mounted) {
        SplodeSnackbar.show(
          context: context,
          message: friendlyAuthError(e),
          type: SnackbarType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLinking = false);
      }
    }
  }

  void _showAlreadyLinkedDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => SplodeDialog(
        title: 'Account Already Linked',
        icon: Icons.info_outline_rounded,
        iconColor: SplodeColors.goldHighlight,
        borderColor: SplodeColors.gold.withValues(alpha: 0.35),
        content: Text(
          'This Google account is already used by another Splode profile.\n\nPick a different Google account to keep your guest progress.',
          style: SplodeTextStyles.inter(
            fontSize: 14,
            color: Colors.white.withValues(alpha: 0.78),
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
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                onPressed: _isLinking ? null : _handleTransferAccount,
                icon: _isLinking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: SplodeColors.goldHighlight,
                        ),
                      )
                    : Image.asset(
                        'assets/icons/google.png',
                        width: 17,
                        height: 17,
                        fit: BoxFit.contain,
                      ),
                label: Text(
                  _isLinking ? 'LINKING...' : 'TRANSFER WITH GOOGLE',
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
        leading: Image.asset(
          'assets/icons/google.png',
          width: 20,
          height: 20,
          fit: BoxFit.contain,
        ),
        title: 'Google',
        subtitle: email ?? 'Account linked via Google',
        accentColor: Colors.white,
        trailing: const Icon(
          Icons.check_circle_rounded,
          color: SplodeColors.teal,
          size: 20,
        ),
      ),
    );
  }
}
