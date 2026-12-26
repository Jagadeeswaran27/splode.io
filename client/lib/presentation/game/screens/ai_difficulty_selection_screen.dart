import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/grid_size_option.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/models/ai_difficulty_data.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/widgets/ai_difficulty_card.dart';
import 'package:client/presentation/game/widgets/pass_and_play_grid_selector.dart';
import 'package:client/presentation/game/widgets/ranked_mode_prompt_dialog.dart';

/// VS Bot opponent & grid size selection carousel screen.
class AiDifficultySelectionScreen extends ConsumerStatefulWidget {
  const AiDifficultySelectionScreen({super.key});

  @override
  ConsumerState<AiDifficultySelectionScreen> createState() =>
      _AiDifficultySelectionScreenState();
}

class _AiDifficultySelectionScreenState
    extends ConsumerState<AiDifficultySelectionScreen> {
  late final PageController _pageController;
  int _currentIndex = 1; // Default to Medium
  GridSizeOption _selectedGridSize = GridSizeOption.medium;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      viewportFraction: 0.7,
      initialPage: _currentIndex,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _startBotMatch() async {
    final difficulty = AiDifficulty.values[_currentIndex];
    final data = kAiDifficulties[difficulty]!;
    final isHardOrExpert =
        difficulty == AiDifficulty.hard || difficulty == AiDifficulty.expert;
    final isOnline = ref.read(connectivityProvider).value ?? false;

    bool isRanked = false;
    if (isHardOrExpert) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => RankedModePromptDialog(
          difficulty: difficulty,
          botName: data.botName,
          isOnline: isOnline,
        ),
      );
      if (choice == null) return;
      isRanked = choice;
    }

    final config = MatchConfig(
      rows: _selectedGridSize.rows,
      cols: _selectedGridSize.cols,
      players: [
        const PlayerConfig(
          id: 'p1',
          name: 'Player 1',
          colorValue: 0xFFD4A44C,
        ),
        PlayerConfig(
          id: 'p2',
          name: data.botName,
          colorValue: data.color.toARGB32(),
          isAi: true,
          aiDifficulty: difficulty,
        ),
      ],
      isRanked: isRanked,
    );

    ref.read(matchConfigProvider.notifier).set(config);
    ref.read(gameStateProvider.notifier).initialize(config);

    if (!mounted) return;
    context.pushReplacement('/local_match');
  }

  @override
  Widget build(BuildContext context) {
    final isShort = context.isShortScreen;

    final bodyContent = [
      SizedBox(height: isShort ? 12 : 16),
      _buildSectionTitle('GRID SIZE'),
      SizedBox(height: isShort ? 8 : 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: PassAndPlayGridSelector(
          selected: _selectedGridSize,
          onChanged: (option) => setState(() => _selectedGridSize = option),
        ),
      ),
      SizedBox(height: isShort ? 12 : 16),
      _buildSectionTitle('SLIDE TO CHANGE DIFFICULTY'),
      SizedBox(height: isShort ? 8 : 12),
      if (isShort)
        SizedBox(height: 290, child: _buildCarousel(maxCardHeight: 280))
      else
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxCardHeight = math.min(
                520.0,
                math.max(280.0, constraints.maxHeight - 12.0),
              );
              return _buildCarousel(maxCardHeight: maxCardHeight);
            },
          ),
        ),
      const SizedBox(height: 12),
      _buildIndicators(),
      SizedBox(height: isShort ? 16 : 24),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: AuthButton(
          text: 'START MATCH',
          icon: const Icon(Icons.play_arrow_rounded),
          style: AuthButtonStyle.primary,
          onPressed: _startBotMatch,
        ),
      ),
      SizedBox(height: isShort ? 24 : 32),
    ];

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'SELECT OPPONENT'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: ResponsiveContentContainer(
              maxWidth: SplodeBreakpoints.maxContentWidth,
              child: isShort
                  ? SingleChildScrollView(child: Column(children: bodyContent))
                  : Column(children: bodyContent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCarousel({required double maxCardHeight}) {
    return PageView.builder(
      controller: _pageController,
      onPageChanged: (idx) => setState(() => _currentIndex = idx),
      itemCount: AiDifficulty.values.length,
      physics: const BouncingScrollPhysics(),
      itemBuilder: (context, index) {
        return AnimatedBuilder(
          animation: _pageController,
          builder: (context, _) {
            final distance = _pageController.position.haveDimensions
                ? (_pageController.page! - index).abs().clamp(0.0, 1.0)
                : (index == _currentIndex ? 0.0 : 1.0);
            final interpolation = 1.0 - distance;
            final scale = 0.75 + (0.25 * interpolation);
            final difficulty = AiDifficulty.values[index];

            return Center(
              child: SizedBox(
                height: Curves.easeOutCubic.transform(scale) * maxCardHeight,
                child: AiDifficultyCard(
                  difficulty: difficulty,
                  interpolation: interpolation,
                  onTap: () {
                    if (interpolation < 1.0) {
                      _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildIndicators() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(AiDifficulty.values.length, (index) {
        final isSelected = index == _currentIndex;
        final color = kAiDifficulties[AiDifficulty.values[index]]!.color;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 6),
          width: isSelected ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isSelected ? color : Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(4),
            boxShadow: isSelected
                ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6)]
                : null,
          ),
        );
      }),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    SplodeColors.gold.withValues(alpha: 0.8),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Text(
              title,
              style: SplodeTextStyles.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: SplodeColors.gold,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(width: 16),
            Container(
              width: 48,
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    SplodeColors.gold.withValues(alpha: 0.8),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
