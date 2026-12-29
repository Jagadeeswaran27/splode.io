import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/data/services/push_notification_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/settings/providers/notification_prefs_provider.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

/// Persisted push notification preferences backed by Supabase & Android FCM.
/// Disables category toggles when OS-level notification permission is off and
/// refreshes permission state automatically when returning from OS settings.
class SettingsNotificationsCard extends ConsumerStatefulWidget {
  const SettingsNotificationsCard({super.key});

  @override
  ConsumerState<SettingsNotificationsCard> createState() =>
      _SettingsNotificationsCardState();
}

class _SettingsNotificationsCardState
    extends ConsumerState<SettingsNotificationsCard> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref
              .read(notificationPrefsProvider.notifier)
              .refreshPermissionStatus();
        }
      },
    );
    Future.microtask(() {
      if (mounted) {
        ref.read(notificationPrefsProvider.notifier).refreshPermissionStatus();
      }
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = ref.watch(currentUserProvider) != null;
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);

    final togglesEnabled = isSignedIn && prefs.isPermissionGranted;
    final showPermissionBanner =
        isSignedIn &&
        !prefs.isLoading &&
        (prefs.permissionStatus == NotificationPermissionStatus.denied ||
            prefs.permissionStatus ==
                NotificationPermissionStatus.notDetermined);
    final isDenied =
        prefs.permissionStatus == NotificationPermissionStatus.denied;

    return SettingsSectionCard(
      title: 'NOTIFICATIONS',
      child: Column(
        children: [
          if (showPermissionBanner) ...[
            _PermissionDisabledBanner(
              isDenied: isDenied,
              onAction: notifier.enableNotifications,
            ),
            const SettingsDivider(),
          ],
          SettingsRow(
            icon: Icons.sports_esports_rounded,
            title: 'Match Invites',
            subtitle: 'Alerts when friends challenge you',
            enabled: togglesEnabled,
            trailing: SplodeOrbToggle(
              value: prefs.matchInvites,
              enabled: togglesEnabled,
              onChanged: notifier.setMatchInvites,
            ),
          ),
          const SettingsDivider(),
          SettingsRow(
            icon: Icons.person_add_alt_1_rounded,
            title: 'Friend Requests',
            subtitle: 'Requests and accepted friends',
            enabled: togglesEnabled,
            trailing: SplodeOrbToggle(
              value: prefs.friendRequests,
              enabled: togglesEnabled,
              onChanged: notifier.setFriendRequests,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionDisabledBanner extends StatelessWidget {
  final bool isDenied;
  final VoidCallback onAction;

  const _PermissionDisabledBanner({
    required this.isDenied,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SplodeColors.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.28),
          width: 0.9,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: SplodeColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: SplodeColors.gold.withValues(alpha: 0.30),
                    width: 0.8,
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.notifications_off_rounded,
                  size: 18,
                  color: SplodeColors.goldHighlight,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Notifications Off',
                      style: SplodeTextStyles.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDenied
                          ? 'Turn on in device settings'
                          : 'Allow invites and friend alerts',
                      style: SplodeTextStyles.inter(
                        fontSize: 11.5,
                        color: Colors.white60,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: SplodeColors.goldHighlight,
                backgroundColor: SplodeColors.gold.withValues(alpha: 0.12),
                side: BorderSide(
                  color: SplodeColors.gold.withValues(alpha: 0.45),
                  width: 0.9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                isDenied ? 'OPEN SETTINGS' : 'ENABLE',
                style: SplodeTextStyles.outfit(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
