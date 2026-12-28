import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';
import 'package:client/presentation/settings/widgets/chain_speed_preview.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

/// Persisted gameplay feel preferences (haptics, emotes, chain-reaction speed).
class SettingsGameplayCard extends ConsumerWidget {
  const SettingsGameplayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return SettingsSectionCard(
      title: 'GAMEPLAY & FEEL',
      child: Column(
        children: [
          SettingsRow(
            icon: Icons.vibration_rounded,
            title: 'Haptics',
            subtitle: 'Vibration on taps',
            trailing: SplodeOrbToggle(
              value: settings.hapticsEnabled,
              onChanged: notifier.setHapticsEnabled,
            ),
          ),
          const SettingsDivider(),
          SettingsRow(
            icon: Icons.mood_rounded,
            title: 'Match Emotes',
            subtitle: 'Show and send reactions online',
            trailing: SplodeOrbToggle(
              value: settings.emotesEnabled,
              onChanged: notifier.setEmotesEnabled,
            ),
          ),
          const SettingsDivider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: SplodeColors.gold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: SplodeColors.gold.withValues(alpha: 0.28),
                          width: 0.9,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.bolt_rounded,
                        size: 19,
                        color: SplodeColors.gold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chain Speed',
                            style: SplodeTextStyles.outfit(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Pace of explosions and flying orbs',
                            style: SplodeTextStyles.inter(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ChainSpeedPreview(speed: settings.chainSpeed),
                const SizedBox(height: 10),
                SplodeSegmentedControl<ChainAnimationSpeed>(
                  compact: true,
                  enableHaptics: true,
                  selected: settings.chainSpeed,
                  onChanged: notifier.setChainSpeed,
                  items: [
                    for (final speed in ChainAnimationSpeed.values)
                      SplodeSegmentItem(
                        value: speed,
                        label: speed.label.toUpperCase(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
