import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

/// UI-only preview section for upcoming push notification preferences.
class SettingsNotificationsCard extends StatelessWidget {
  const SettingsNotificationsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const SettingsSectionCard(
      title: 'NOTIFICATIONS',
      badgeLabel: 'COMING SOON',
      accentColor: SplodeColors.gold,
      child: Column(
        children: [
          SettingsRow(
            icon: Icons.sports_esports_rounded,
            title: 'Match Invites',
            subtitle: 'Alerts when friends challenge you or share a room',
            accentColor: Colors.white54,
            enabled: false,
            trailing: SplodeOrbToggle(value: false, enabled: false),
          ),
          SettingsDivider(),
          SettingsRow(
            icon: Icons.person_add_alt_1_rounded,
            title: 'Friend Requests',
            subtitle: 'Notify when someone sends a friend request',
            accentColor: Colors.white54,
            enabled: false,
            trailing: SplodeOrbToggle(value: false, enabled: false),
          ),
          SettingsDivider(),
          SettingsRow(
            icon: Icons.notifications_active_rounded,
            title: 'Turn Reminders',
            subtitle: 'Gentle ping when returning to an active match',
            accentColor: Colors.white54,
            enabled: false,
            trailing: SplodeOrbToggle(value: false, enabled: false),
          ),
        ],
      ),
    );
  }
}
