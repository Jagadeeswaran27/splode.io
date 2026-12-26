import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/game/models/offline_lobby_player.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/widgets/pass_and_play_add_slot.dart';
import 'package:client/presentation/game/widgets/pass_and_play_grid_selector.dart';
import 'package:client/presentation/game/widgets/pass_and_play_player_row.dart';

export 'package:client/presentation/game/models/offline_lobby_player.dart'
    show GridSizeOption, kPlayerColors;

/// Pass & Play setup screen with stacked player cards, auto-swapping colors,
/// Easy/Medium bot support, and a strict 1-bot session cap.
class OfflineMatchSetupScreen extends ConsumerStatefulWidget {
  const OfflineMatchSetupScreen({super.key});

  @override
  ConsumerState<OfflineMatchSetupScreen> createState() =>
      _OfflineMatchSetupScreenState();
}

class _OfflineMatchSetupScreenState
    extends ConsumerState<OfflineMatchSetupScreen> {
  GridSizeOption _selectedGridSize = GridSizeOption.medium;
  late List<OfflineLobbySeat> _seats;

  int get _botCount => _seats.where((s) => s.isAi).length;
  bool get _botLimitReached => _botCount >= kMaxPassAndPlayBots;

  @override
  void initState() {
    super.initState();
    _seats = List.generate(
      2,
      (i) => OfflineLobbySeat(
        nameController: TextEditingController(text: 'Player ${i + 1}'),
        color: kPlayerColors[i],
      ),
    );
  }

  @override
  void dispose() {
    for (final seat in _seats) {
      seat.dispose();
    }
    super.dispose();
  }

  void _onGridSizeChanged(GridSizeOption option) {
    setState(() {
      _selectedGridSize = option;
      while (_seats.length > option.maxPlayers) {
        _seats.removeLast().dispose();
      }
    });
  }

  void _addPlayer() {
    if (_seats.length >= _selectedGridSize.maxPlayers) return;
    setState(() {
      final usedColors = _seats.map((s) => s.color).toSet();
      final availableColor = kPlayerColors.firstWhere(
        (c) => !usedColors.contains(c),
        orElse: () => kPlayerColors[_seats.length % kPlayerColors.length],
      );
      _seats.add(
        OfflineLobbySeat(
          nameController: TextEditingController(
            text: 'Player ${_seats.length + 1}',
          ),
          color: availableColor,
        ),
      );
    });
  }

  void _removePlayer(int index) {
    if (_seats.length <= 2) return;
    setState(() {
      _seats[index].dispose();
      _seats.removeAt(index);
      // Re-number untouched default names so seats stay intuitive.
      for (int i = 0; i < _seats.length; i++) {
        final text = _seats[i].nameController.text.trim();
        if (RegExp(r'^(Player|Bot) \d+$').hasMatch(text)) {
          _seats[i].nameController.text =
              _seats[i].isAi ? 'Bot ${i + 1}' : 'Player ${i + 1}';
        }
      }
    });
  }

  void _selectColor(int index, Color newColor) {
    final currentColor = _seats[index].color;
    if (currentColor == newColor) return;

    setState(() {
      final otherIndex = _seats.indexWhere((s) => s.color == newColor);
      if (otherIndex != -1 && otherIndex != index) {
        // Auto-swap colors so seats are always uniquely colored.
        _seats[otherIndex].color = currentColor;
      }
      _seats[index].color = newColor;
    });
  }

  void _selectRole(int index, AiDifficulty? difficulty) {
    if (index == 0) return;
    final seat = _seats[index];

    if (difficulty == null) {
      setState(() {
        seat.isAi = false;
        if (RegExp(r'^Bot \d+$').hasMatch(seat.nameController.text.trim())) {
          seat.nameController.text = 'Player ${index + 1}';
        }
      });
      return;
    }

    if (!seat.isAi && _botLimitReached) {
      SplodeSnackbar.show(
        context: context,
        message: 'Only 1 bot is allowed in Pass & Play.',
        type: SnackbarType.info,
      );
      return;
    }

    setState(() {
      seat.isAi = true;
      seat.aiDifficulty = difficulty;
      if (RegExp(r'^Player \d+$').hasMatch(seat.nameController.text.trim())) {
        seat.nameController.text = 'Bot ${index + 1}';
      }
    });
  }

  void _startMatch() {
    final players = List.generate(_seats.length, (i) {
      final seat = _seats[i];
      final rawName = seat.nameController.text.trim();
      return PlayerConfig(
        id: 'p${i + 1}',
        name: rawName.isEmpty
            ? (seat.isAi ? 'Bot ${i + 1}' : 'Player ${i + 1}')
            : rawName,
        colorValue: seat.color.toARGB32(),
        isAi: seat.isAi,
        aiDifficulty: seat.isAi ? seat.aiDifficulty : null,
      );
    });

    final config = MatchConfig(
      rows: _selectedGridSize.rows,
      cols: _selectedGridSize.cols,
      players: players,
    );

    ref.read(matchConfigProvider.notifier).set(config);
    ref.read(gameStateProvider.notifier).initialize(config);
    context.pushReplacement('/local_match');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'MATCH SETUP'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: context.isLandscape && context.screenWidth >= 600
                ? _buildLandscapeLayout()
                : _buildPortraitLayout(),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitLayout() {
    return ResponsiveContentContainer(
      maxWidth: SplodeBreakpoints.maxContentWidth,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                20,
                context.isCompact ? 8 : 14,
                20,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderLabel('GRID SIZE'),
                  const SizedBox(height: 10),
                  PassAndPlayGridSelector(
                    selected: _selectedGridSize,
                    onChanged: _onGridSizeChanged,
                  ),
                  const SizedBox(height: 22),
                  _buildLobbyHeader(),
                  const SizedBox(height: 10),
                  ..._buildPlayerListChildren(),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              context.isCompact ? 12 : 20,
            ),
            child: AuthButton(
              text: 'START MATCH',
              icon: const Icon(Icons.play_arrow_rounded),
              style: AuthButtonStyle.primary,
              onPressed: _startMatch,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeLayout() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: SplodeBreakpoints.maxArenaWidth,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 280,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderLabel('GRID SIZE'),
                      const SizedBox(height: 10),
                      PassAndPlayGridSelector(
                        selected: _selectedGridSize,
                        onChanged: _onGridSizeChanged,
                      ),
                      const SizedBox(height: 22),
                      AuthButton(
                        text: 'START MATCH',
                        icon: const Icon(Icons.play_arrow_rounded),
                        style: AuthButtonStyle.primary,
                        onPressed: _startMatch,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildLobbyHeader(),
                      const SizedBox(height: 10),
                      ..._buildPlayerListChildren(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: SplodeTextStyles.outfit(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: SplodeColors.gold,
          letterSpacing: 3.2,
        ),
      ),
    );
  }

  Widget _buildLobbyHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            'PLAYERS',
            style: SplodeTextStyles.outfit(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: SplodeColors.gold,
              letterSpacing: 3.2,
            ),
          ),
          const Spacer(),
          Text(
            '$_botCount/$kMaxPassAndPlayBots BOT',
            style: SplodeTextStyles.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _botLimitReached
                  ? SplodeColors.goldHighlight.withValues(alpha: 0.85)
                  : Colors.white38,
              letterSpacing: 0.8,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPlayerListChildren() {
    final children = <Widget>[];
    for (int i = 0; i < _seats.length; i++) {
      final takenByOthers = <Color>{
        for (int j = 0; j < _seats.length; j++)
          if (j != i) _seats[j].color,
      };
      children.add(
        PassAndPlayPlayerRow(
          index: i,
          seat: _seats[i],
          canRemove: i >= 2,
          botLimitReached: _botLimitReached,
          takenByOthers: takenByOthers,
          onSelectColor: (c) => _selectColor(i, c),
          onSelectRole: (diff) => _selectRole(i, diff),
          onRemove: i >= 2 ? () => _removePlayer(i) : null,
        ),
      );
      children.add(const SizedBox(height: 10));
    }

    final showAddSlot = _seats.length < 4;
    if (showAddSlot) {
      final canAdd = _seats.length < _selectedGridSize.maxPlayers;
      children.add(
        PassAndPlayAddSlot(
          enabled: canAdd,
          currentCount: _seats.length,
          maxCount: _selectedGridSize.maxPlayers,
          onTap: canAdd
              ? _addPlayer
              : () => SplodeSnackbar.show(
                  context: context,
                  message: 'Small grids only support up to 2 players.',
                  type: SnackbarType.info,
                ),
        ),
      );
    }

    return children;
  }
}
