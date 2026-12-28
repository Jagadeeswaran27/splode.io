import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';
import 'package:client/presentation/settings/widgets/settings_section_card.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

/// Unified audio settings card synced with the HUD mute toggle.
class SettingsAudioCard extends ConsumerWidget {
  const SettingsAudioCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final effective = settings.effectiveVolume;
    final isSilent = effective <= 0.001;
    final pct = (effective * 100).round();

    return SettingsSectionCard(
      title: 'AUDIO',
      child: Column(
        children: [
          SettingsRow(
            icon: settings.isMuted
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            title: 'Sound',
            accentColor:
                settings.isMuted ? SplodeColors.danger : SplodeColors.gold,
            trailing: SplodeOrbToggle(
              value: !settings.isMuted,
              onChanged: (enabled) => notifier.setMuted(!enabled),
            ),
          ),
          const SettingsDivider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      isSilent
                          ? Icons.music_off_rounded
                          : Icons.music_note_rounded,
                      size: 19,
                      color: isSilent ? Colors.white38 : SplodeColors.gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Volume',
                        style: SplodeTextStyles.outfit(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isSilent ? Colors.white54 : Colors.white,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    Text(
                      settings.isMuted ? 'MUTED' : '$pct%',
                      style: SplodeTextStyles.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isSilent
                            ? Colors.white38
                            : SplodeColors.goldHighlight,
                        letterSpacing: settings.isMuted ? 1.0 : 0.4,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor:
                        settings.isMuted ? Colors.white24 : SplodeColors.gold,
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.08),
                    thumbColor: settings.isMuted
                        ? Colors.white38
                        : SplodeColors.goldHighlight,
                    overlayColor: SplodeColors.gold.withValues(alpha: 0.14),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 15,
                    ),
                    trackShape: const RoundedRectSliderTrackShape(),
                  ),
                  child: Slider(
                    value: settings.volume.clamp(0.0, 1.0),
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    onChanged: notifier.setVolume,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
