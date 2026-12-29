import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/settings/providers/notification_prefs_provider.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

/// Persisted push notification preferences backed by Supabase & Android FCM.
class SettingsNotificationsCard extends ConsumerWidget {
  const SettingsNotificationsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSignedIn = ref.watch(currentUserProvider) != null;
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);

    return SettingsSectionCard(
      title: 'NOTIFICATIONS',
      child: Column(
        children: [
          SettingsRow(
            icon: Icons.sports_esports_rounded,
            title: 'Match Invites',
            subtitle: 'Alerts when friends challenge you',
            enabled: isSignedIn,
            trailing: SplodeOrbToggle(
              value: prefs.matchInvites,
              enabled: isSignedIn,
              onChanged: notifier.setMatchInvites,
            ),
          ),
          const SettingsDivider(),
          SettingsRow(
            icon: Icons.person_add_alt_1_rounded,
            title: 'Friend Requests',
            subtitle: 'Requests and accepted friends',
            enabled: isSignedIn,
            trailing: SplodeOrbToggle(
              value: prefs.friendRequests,
              enabled: isSignedIn,
              onChanged: notifier.setFriendRequests,
            ),
          ),
        ],
      ),
    );
  }
}
