import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/services/backend_api_client.dart';
import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/settings/widgets/delete_account_dialog.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';

/// Local storage management, sign-out, account deletion, and app build footer.
class SettingsDataAboutSection extends ConsumerStatefulWidget {
  static const String appVersionLabel = 'SPLODE.IO · v0.1.0 (3)';

  const SettingsDataAboutSection({super.key});

  @override
  ConsumerState<SettingsDataAboutSection> createState() =>
      _SettingsDataAboutSectionState();
}

class _SettingsDataAboutSectionState
    extends ConsumerState<SettingsDataAboutSection> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isGuest = ref.watch(userProfileProvider).value?.isGuest ?? false;
    final canDelete = user != null && !_deleting;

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
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white38,
                  size: 20,
                ),
                onTap: () => _confirmClearSavedGame(context),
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
                onTap: () => _confirmSignOut(context, isGuest: isGuest),
              ),
              if (user != null) ...[
                const SettingsDivider(),
                SettingsRow(
                  icon: Icons.delete_forever_rounded,
                  title: 'Delete Account',
                  subtitle: 'Permanently remove your account and data',
                  accentColor: SplodeColors.danger,
                  titleColor: SplodeColors.danger,
                  enabled: canDelete,
                  trailing: _deleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: SplodeColors.danger,
                          ),
                        )
                      : Icon(
                          Icons.chevron_right_rounded,
                          color: SplodeColors.danger.withValues(alpha: 0.7),
                          size: 20,
                        ),
                  onTap: () => _confirmDeleteAccount(context, isGuest: isGuest),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        Center(
          child: Text(
            SettingsDataAboutSection.appVersionLabel,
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

  Future<void> _confirmClearSavedGame(BuildContext context) async {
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
    BuildContext context, {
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

  Future<void> _confirmDeleteAccount(
    BuildContext context, {
    required bool isGuest,
  }) async {
    SplodeHaptics.lightImpact();
    final isOnline = ref.read(connectivityProvider).value ?? true;
    if (!isOnline) {
      SplodeSnackbar.show(
        context: context,
        message: 'Connect to the internet to delete your account.',
        type: SnackbarType.error,
      );
      return;
    }

    final confirmed = await showDeleteAccountDialog(
      context,
      isGuest: isGuest,
    );
    if (!confirmed || !context.mounted) return;

    setState(() => _deleting = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlayRoute = pushDeletingAccountOverlay(navigator);
    try {
      await ref.read(authLogicProvider).deleteAccount();
      await ref.read(gamePersistenceServiceProvider).clearSavedGame();
      if (overlayRoute.isActive) {
        navigator.removeRoute(overlayRoute);
      }
      if (context.mounted) {
        SplodeSnackbar.show(
          context: context,
          message: 'Your account has been deleted.',
          type: SnackbarType.info,
        );
      }
    } on BackendApiException catch (e) {
      if (overlayRoute.isActive) {
        navigator.removeRoute(overlayRoute);
      }
      if (context.mounted) {
        SplodeSnackbar.show(
          context: context,
          message: e.message,
          type: SnackbarType.error,
        );
      }
    } catch (_) {
      if (overlayRoute.isActive) {
        navigator.removeRoute(overlayRoute);
      }
      if (context.mounted) {
        SplodeSnackbar.show(
          context: context,
          message: 'Failed to delete account. Please try again.',
          type: SnackbarType.error,
        );
      }
    } finally {
      if (overlayRoute.isActive) {
        navigator.removeRoute(overlayRoute);
      }
      if (mounted) setState(() => _deleting = false);
    }
  }
}
