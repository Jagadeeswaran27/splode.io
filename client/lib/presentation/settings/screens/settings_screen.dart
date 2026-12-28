import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/settings/widgets/settings_account_section.dart';
import 'package:client/presentation/settings/widgets/settings_audio_card.dart';
import 'package:client/presentation/settings/widgets/settings_data_about_section.dart';
import 'package:client/presentation/settings/widgets/settings_gameplay_card.dart';
import 'package:client/presentation/settings/widgets/settings_notifications_card.dart';

/// Game settings screen styled with Splode's obsidian, gold, and teal palette.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'SETTINGS'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: context.isLandscape && context.screenWidth >= 600
                ? const _LandscapeSettingsBody()
                : const _PortraitSettingsBody(),
          ),
        ],
      ),
    );
  }
}

class _PortraitSettingsBody extends StatelessWidget {
  const _PortraitSettingsBody();

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      physics: BouncingScrollPhysics(),
      child: ResponsiveContentContainer(
        maxWidth: SplodeBreakpoints.maxContentWidth,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsAccountSection(),
              SizedBox(height: 22),
              SettingsAudioCard(),
              SizedBox(height: 22),
              SettingsGameplayCard(),
              SizedBox(height: 22),
              SettingsNotificationsCard(),
              SizedBox(height: 22),
              SettingsDataAboutSection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandscapeSettingsBody extends StatelessWidget {
  const _LandscapeSettingsBody();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: SplodeBreakpoints.maxArenaWidth,
        ),
        child: const SingleChildScrollView(
          physics: BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsAudioCard(),
                    SizedBox(height: 22),
                    SettingsGameplayCard(),
                  ],
                ),
              ),
              SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsAccountSection(),
                    SizedBox(height: 22),
                    SettingsNotificationsCard(),
                    SizedBox(height: 22),
                    SettingsDataAboutSection(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
