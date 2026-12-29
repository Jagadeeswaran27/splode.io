import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/online_match_arena_card.dart';
import 'package:client/presentation/online/widgets/online_match_options_card.dart';
import 'package:client/presentation/online/widgets/online_rating_hero.dart';

/// Clean, focused online matchmaking screen wired to the Go WebSocket server.
class OnlineMatchmakingScreen extends ConsumerStatefulWidget {
  const OnlineMatchmakingScreen({super.key});

  @override
  ConsumerState<OnlineMatchmakingScreen> createState() =>
      _OnlineMatchmakingScreenState();
}

class _OnlineMatchmakingScreenState
    extends ConsumerState<OnlineMatchmakingScreen> {
  OnlineMode _selectedMode = OnlineMode.ranked;
  OnlineGridOption _selectedGrid = OnlineGridOption.medium;
  OnlineTimeControl _selectedTime = OnlineTimeControl.rapid;

  static const _matchFoundRevealDuration = Duration(seconds: 5);

  int _elapsedSeconds = 0;
  int _switchEpoch = 0;
  bool _showMatchFound = false;
  Timer? _searchTimer;
  Timer? _revealTimer;

  bool _isSearchingPhase(OnlineMatchPhase phase) =>
      phase == OnlineMatchPhase.connecting || phase == OnlineMatchPhase.queued;

  @override
  void dispose() {
    _searchTimer?.cancel();
    _revealTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _searchTimer?.cancel();
    _elapsedSeconds = 0;
    _searchTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsedSeconds++);
    });
  }

  void _stopTimer() {
    _searchTimer?.cancel();
    _searchTimer = null;
  }

  void _startMatchFoundReveal() {
    _stopTimer();
    _revealTimer?.cancel();
    ref.read(audioProvider).playMatchFoundSfx();
    // Keep _switchEpoch unchanged so OnlineMatchArenaCard morphs in-place.
    setState(() => _showMatchFound = true);
    _revealTimer = Timer(_matchFoundRevealDuration, () async {
      if (!mounted) return;
      final currentPhase = ref.read(onlineMatchProvider).phase;
      if (currentPhase == OnlineMatchPhase.playing) {
        await context.push('/online/match');
      }
      if (mounted) {
        setState(() {
          _showMatchFound = false;
          _switchEpoch++;
        });
        ref.read(audioProvider).playMenuMusic();
      }
    });
  }

  void _startSearch(bool isOnline) {
    if (!isOnline) {
      SplodeSnackbar.show(
        context: context,
        message: 'Connect to the internet to play online.',
        type: SnackbarType.error,
      );
      return;
    }

    _startTimer();
    ref.read(onlineMatchProvider.notifier).startQueue(
          mode: _selectedMode,
          grid: _selectedGrid,
          timeControl: _selectedTime,
        );
  }

  void _cancelSearch() {
    _stopTimer();
    ref.read(onlineMatchProvider.notifier).cancelQueue();
    setState(() => _elapsedSeconds = 0);
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(connectivityProvider).value ?? true;
    final profile = ref.watch(userProfileProvider).value;
    final matchState = ref.watch(onlineMatchProvider);
    final username = profile?.username ?? 'Player';
    final blastPoints = profile?.blastPoints ?? 1200;
    final accent = _selectedMode == OnlineMode.ranked
        ? SplodeColors.gold
        : SplodeColors.teal;
    final isSearching = _isSearchingPhase(matchState.phase);

    ref.listen<OnlineMatchState>(onlineMatchProvider, (prev, next) {
      final wasSearching = prev != null && _isSearchingPhase(prev.phase);
      final nowSearching = _isSearchingPhase(next.phase);
      final enteringMatchFromSearch =
          wasSearching && next.phase == OnlineMatchPhase.playing;
      if (wasSearching != nowSearching && !enteringMatchFromSearch) {
        _switchEpoch++;
      }
      if (wasSearching != nowSearching && nowSearching) {
        if (_searchTimer == null) {
          _startTimer();
        }
        ref.read(audioProvider).playSearchMusic();
      }
      if (next.errorMessage != null && next.errorMessage != prev?.errorMessage) {
        SplodeSnackbar.show(
          context: context,
          message: next.errorMessage!,
          type: SnackbarType.error,
        );
        ref.read(onlineMatchProvider.notifier).clearError();
      }
      if (next.phase == OnlineMatchPhase.playing &&
          prev?.phase != OnlineMatchPhase.playing) {
        _startMatchFoundReveal();
      }
      if (next.phase == OnlineMatchPhase.idle && _showMatchFound) {
        _revealTimer?.cancel();
        _revealTimer = null;
        setState(() {
          _showMatchFound = false;
          _switchEpoch++;
        });
      }
      if (next.phase == OnlineMatchPhase.idle &&
          (prev?.phase == OnlineMatchPhase.queued ||
              prev?.phase == OnlineMatchPhase.connecting)) {
        _stopTimer();
        ref.read(audioProvider).playMenuMusic();
      }
    });

    final snapshot = matchState.snapshot;
    final showReveal = _showMatchFound && snapshot != null;

    return PopScope(
      canPop: !showReveal,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _revealTimer?.cancel();
          if (isSearching) {
            _stopTimer();
            ref.read(audioProvider).playMenuMusic();
            ref.read(onlineMatchProvider.notifier).cancelQueue();
          }
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: SplodeColors.background,
        appBar: SplodeAppBar(
          title: 'DUEL',
          showLeading: !isSearching && !showReveal,
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ConstellationBackground(),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: context.isShortScreen ? 8 : 16,
                  ),
                  child: ResponsiveContentContainer(
                    maxWidth: SplodeBreakpoints.maxMenuWidth,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                            animation,
                          ),
                          child: child,
                        ),
                      ),
                      child: (isSearching || showReveal)
                          ? OnlineMatchArenaCard(
                              key: ValueKey('arena_$_switchEpoch'),
                              isMatched: showReveal,
                              username: username,
                              avatarUrl: profile?.avatarUrl,
                              blastPoints: blastPoints,
                              mode: _selectedMode,
                              grid: _selectedGrid,
                              timeControl: _selectedTime,
                              elapsedSeconds: _elapsedSeconds,
                              onCancel: _cancelSearch,
                              snapshot: snapshot,
                              myUserId: matchState.myUserId,
                              revealDuration: _matchFoundRevealDuration,
                            )
                          : Column(
                              key: ValueKey('setup_$_switchEpoch'),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                OnlineRatingHero(
                                  username: profile?.username,
                                  blastPoints: profile?.blastPoints,
                                  isOnline: isOnline,
                                  accentColor: accent,
                                ),
                                SizedBox(
                                  height: context.isShortScreen ? 16 : 24,
                                ),
                                OnlineMatchOptionsCard(
                                  mode: _selectedMode,
                                  grid: _selectedGrid,
                                  timeControl: _selectedTime,
                                  onModeChanged: (m) =>
                                      setState(() => _selectedMode = m),
                                  onGridChanged: (g) =>
                                      setState(() => _selectedGrid = g),
                                  onTimeChanged: (t) =>
                                      setState(() => _selectedTime = t),
                                ),
                                SizedBox(
                                  height: context.isShortScreen ? 16 : 20,
                                ),
                                AuthButton(
                                  text: isOnline ? 'Play' : 'Offline',
                                  icon: Icon(
                                    isOnline
                                        ? Icons.play_arrow_rounded
                                        : Icons.wifi_off_rounded,
                                  ),
                                  style: AuthButtonStyle.primary,
                                  onPressed: () => _startSearch(isOnline),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _selectedMode == OnlineMode.ranked
                                      ? 'Matched by BP · Win or lose rating'
                                      : 'Matched casually · No BP change',
                                  textAlign: TextAlign.center,
                                  style: SplodeTextStyles.inter(
                                    fontSize: 12,
                                    color: Colors.white38,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
