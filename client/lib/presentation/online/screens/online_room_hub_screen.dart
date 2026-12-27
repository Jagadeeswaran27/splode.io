import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/providers/online_room_provider.dart';
import 'package:client/presentation/online/widgets/online_create_room_card.dart';
import 'package:client/presentation/online/widgets/online_join_room_card.dart';

/// Entry screen for unranked custom rooms (create or join by 5-digit code).
class OnlineRoomHubScreen extends ConsumerStatefulWidget {
  const OnlineRoomHubScreen({super.key});

  @override
  ConsumerState<OnlineRoomHubScreen> createState() =>
      _OnlineRoomHubScreenState();
}

class _OnlineRoomHubScreenState extends ConsumerState<OnlineRoomHubScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkExistingRoom();
    });
  }

  Future<void> _checkExistingRoom() async {
    if (ref.read(onlineRoomProvider).phase == OnlineLobbyPhase.inLobby) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        context.push('/online/rooms/lobby');
      }
      return;
    }
    final isOnline = ref.read(connectivityProvider).value ?? true;
    if (!isOnline) return;
    await ref.read(onlineRoomProvider.notifier).rejoinActiveRoom();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(connectivityProvider).value ?? true;
    final roomState = ref.watch(onlineRoomProvider);
    final matchState = ref.watch(onlineMatchProvider);
    final isLoading = roomState.phase == OnlineLobbyPhase.connecting;
    final activeSnapshot =
        matchState.phase == OnlineMatchPhase.playing ? matchState.snapshot : null;

    ref.listen<OnlineLobbyState>(onlineRoomProvider, (prev, next) {
      if (next.errorMessage != null && next.errorMessage != prev?.errorMessage) {
        SplodeSnackbar.show(
          context: context,
          message: next.errorMessage!,
          type: SnackbarType.error,
        );
        ref.read(onlineRoomProvider.notifier).clearError();
      }
      if (next.phase == OnlineLobbyPhase.inLobby &&
          prev?.phase != OnlineLobbyPhase.inLobby &&
          ModalRoute.of(context)?.isCurrent == true) {
        if (ref.read(onlineMatchProvider).isSpectating) {
          ref.read(onlineMatchProvider.notifier).leaveMatch();
        }
        context.push('/online/rooms/lobby');
      }
    });

    ref.listen<OnlineMatchState>(onlineMatchProvider, (prev, next) {
      if (next.phase == OnlineMatchPhase.playing &&
          prev?.phase != OnlineMatchPhase.playing &&
          ModalRoute.of(context)?.isCurrent == true) {
        context.push('/online/match');
      }
    });

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: SplodeColors.background,
      appBar: const SplodeAppBar(title: 'CUSTOM ROOM'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ConstellationBackground(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: context.isShortScreen ? 10 : 18,
                ),
                child: ResponsiveContentContainer(
                  maxWidth: SplodeBreakpoints.maxMenuWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (activeSnapshot != null) ...[
                        _ActiveMatchBanner(
                          roomCode: activeSnapshot.roomCode,
                          isSpectating: matchState.isSpectating,
                          onTap: () => context.push('/online/match'),
                        ),
                        const SizedBox(height: 16),
                      ],
                      OnlineCreateRoomCard(
                        isLoading: isLoading,
                        isOnline: isOnline,
                        onCreate: ({
                          required maxPlayers,
                          required rows,
                          required cols,
                          required turnSeconds,
                        }) {
                          if (activeSnapshot != null &&
                              !matchState.isSpectating) {
                            SplodeSnackbar.show(
                              context: context,
                              message: activeSnapshot.isCustomRoom
                                  ? 'Still in Room ${activeSnapshot.roomCode}. Tap Rejoin above.'
                                  : 'You already have an active match in progress.',
                              type: SnackbarType.info,
                            );
                            return;
                          }
                          ref.read(onlineRoomProvider.notifier).createRoom(
                                maxPlayers: maxPlayers,
                                rows: rows,
                                cols: cols,
                                turnSeconds: turnSeconds,
                              );
                        },
                      ),
                      const SizedBox(height: 16),
                      OnlineJoinRoomCard(
                        isLoading: isLoading,
                        isOnline: isOnline,
                        onJoin: (code) {
                          if (activeSnapshot != null) {
                            if (activeSnapshot.roomCode == code.trim()) {
                              context.push('/online/match');
                              return;
                            }
                            if (!matchState.isSpectating) {
                              SplodeSnackbar.show(
                                context: context,
                                message: activeSnapshot.isCustomRoom
                                    ? 'Still in Room ${activeSnapshot.roomCode}. Tap Rejoin above.'
                                    : 'You already have an active match in progress.',
                                type: SnackbarType.info,
                              );
                              return;
                            }
                          }
                          ref.read(onlineRoomProvider.notifier).joinRoom(code);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveMatchBanner extends StatelessWidget {
  final String? roomCode;
  final bool isSpectating;
  final VoidCallback onTap;

  const _ActiveMatchBanner({
    required this.roomCode,
    required this.isSpectating,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasRoom = roomCode != null && roomCode!.isNotEmpty;
    final title = hasRoom ? 'ROOM • $roomCode' : 'LIVE MATCH';
    final subtitle = isSpectating
        ? 'Eliminated · Tap to spectate the live match'
        : 'Match in progress · Tap to return';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor: SplodeColors.teal.withValues(alpha: 0.18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: SplodeColors.teal.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: SplodeColors.teal.withValues(alpha: 0.55),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSpectating ? Icons.visibility_rounded : Icons.bolt_rounded,
                size: 20,
                color: SplodeColors.teal,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: SplodeTextStyles.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: SplodeTextStyles.inter(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isSpectating ? 'SPECTATE' : 'REJOIN',
                style: SplodeTextStyles.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: SplodeColors.teal,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: SplodeColors.teal,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
