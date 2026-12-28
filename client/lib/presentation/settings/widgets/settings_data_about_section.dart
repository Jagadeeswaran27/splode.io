import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';

/// Local storage management, sign-out action, and app build footer.
class SettingsDataAboutSection extends ConsumerWidget {
  static const String appVersionLabel = 'SPLODE.IO · v0.1.0 (3)';

  const SettingsDataAboutSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGuest = ref.watch(userProfileProvider).value?.isGuest ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionCard(
          title: 'DATA & SESSION',
          child: Column(
            children: [
              SettingsRow(
                icon: Icons.cleaning_services_rounded,
                title: 'Clear Saved Game',
                subtitle: 'Remove any unfinished local match from this device',
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white38,
                  size: 20,
                ),
                onTap: () => _confirmClearSavedGame(context, ref),
              ),
              const SettingsDivider(),
              SettingsRow(
                icon: Icons.logout_rounded,
                title: 'Sign Out',
                subtitle: isGuest
                    ? 'Warning: Guest progress will be lost'
                    : 'Sign out of this device',
                accentColor: SplodeColors.danger,
                titleColor: SplodeColors.danger,
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: SplodeColors.danger.withValues(alpha: 0.7),
                  size: 20,
                ),
                onTap: () => _confirmSignOut(context, ref, isGuest: isGuest),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Center(
          child: Text(
            appVersionLabel,
            style: SplodeTextStyles.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.30),
              letterSpacing: 2.2,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmClearSavedGame(
    BuildContext context,
    WidgetRef ref,
  ) async {
    SplodeHaptics.lightImpact();
    final confirmed = await showSplodeConfirmDialog(
      context: context,
      title: 'Clear Saved Game?',
      message:
          'This removes any unfinished local Pass & Play or VS Bot match stored on this device. Cloud stats and Battle Archive remain untouched.',
      confirmLabel: 'CLEAR',
      confirmColor: SplodeColors.goldHighlight,
      icon: Icons.cleaning_services_rounded,
      iconColor: SplodeColors.gold,
      borderColor: SplodeColors.gold.withValues(alpha: 0.3),
    );
    if (!confirmed) return;

    await ref.read(gamePersistenceServiceProvider).clearSavedGame();
    if (context.mounted) {
      SplodeSnackbar.show(
        context: context,
        message: 'Local saved game cleared.',
        type: SnackbarType.success,
      );
    }
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    WidgetRef ref, {
    required bool isGuest,
  }) async {
    SplodeHaptics.lightImpact();
    final confirmed = await showSplodeConfirmDialog(
      context: context,
      title: isGuest ? 'Warning' : 'Sign Out?',
      icon: isGuest ? Icons.warning_amber_rounded : Icons.logout_rounded,
      iconColor: SplodeColors.danger,
      borderColor: SplodeColors.danger.withValues(alpha: 0.35),
      message: isGuest
          ? 'You are playing as a Guest. Logging out will permanently delete your progress. Are you sure you want to log out?'
          : 'Are you sure you want to sign out of Splode.io on this device?',
      confirmLabel: 'SIGN OUT',
      confirmColor: SplodeColors.danger,
    );
    if (!confirmed) return;

    await ref.read(authLogicProvider).signOut();
  }
}
