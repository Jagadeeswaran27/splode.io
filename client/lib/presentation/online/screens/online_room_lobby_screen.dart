import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/constellation_background.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';
import 'package:client/presentation/core/widgets/splode_app_bar.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/providers/online_room_provider.dart';
import 'package:client/presentation/online/widgets/online_room_code_card.dart';
import 'package:client/presentation/online/widgets/online_room_player_tile.dart';

/// Waiting lobby displaying the 5-digit room code, seated players, and host Start control.
class OnlineRoomLobbyScreen extends ConsumerWidget {
  const OnlineRoomLobbyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomState = ref.watch(onlineRoomProvider);
    final lobby = roomState.lobby;

    ref.listen<OnlineLobbyState>(onlineRoomProvider, (prev, next) {
      if (next.errorMessage != null && next.errorMessage != prev?.errorMessage) {
        SplodeSnackbar.show(
          context: context,
          message: next.errorMessage!,
          type: SnackbarType.error,
        );
        ref.read(onlineRoomProvider.notifier).clearError();
      }
      if (next.closedReason != null && next.closedReason != prev?.closedReason) {
        SplodeSnackbar.show(
          context: context,
          message: next.closedReason!,
          type: SnackbarType.info,
        );
        ref.read(onlineRoomProvider.notifier).clearClosedReason();
        if (context.canPop()) context.pop();
      }
    });

    ref.listen<OnlineMatchState>(onlineMatchProvider, (prev, next) {
      if (next.phase == OnlineMatchPhase.playing &&
          prev?.phase != OnlineMatchPhase.playing &&
          ModalRoute.of(context)?.isCurrent == true) {
        context.pushReplacement('/online/match');
      }
    });

    if (lobby == null) {
      return Scaffold(
        backgroundColor: SplodeColors.background,
        appBar: const SplodeAppBar(title: 'ROOM LOBBY'),
        body: Center(
          child: Text(
            'No active room.',
            style: SplodeTextStyles.inter(color: Colors.white60),
          ),
        ),
      );
    }

    final isHost = roomState.isHost;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop &&
            ref.read(onlineMatchProvider).phase != OnlineMatchPhase.playing) {
          ref.read(onlineRoomProvider.notifier).leaveRoom();
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: SplodeColors.background,
        appBar: SplodeAppBar(
          title: 'ROOM LOBBY',
          onBack: () {
            ref.read(onlineRoomProvider.notifier).leaveRoom();
            context.pop();
          },
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ConstellationBackground(),
            SafeArea(
              child: ResponsiveContentContainer(
                maxWidth: SplodeBreakpoints.maxMenuWidth,
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OnlineRoomCodeCard(lobby: lobby),
                            const SizedBox(height: 22),
                            Text(
                              'PLAYERS (${lobby.players.length}/${lobby.maxPlayers})',
                              style: SplodeTextStyles.outfit(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: SplodeColors.gold,
                                letterSpacing: 2.6,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (int i = 0; i < lobby.maxPlayers; i++) ...[
                              OnlineRoomPlayerTile(
                                seatNumber: i + 1,
                                player: i < lobby.players.length
                                    ? lobby.players[i]
                                    : null,
                                isMe: i < lobby.players.length &&
                                    lobby.players[i].userId ==
                                        roomState.myUserId,
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isHost)
                            Opacity(
                              opacity: lobby.canStart ? 1.0 : 0.48,
                              child: IgnorePointer(
                                ignoring: !lobby.canStart,
                                child: AuthButton(
                                  text: lobby.canStart
                                      ? 'Start Match'
                                      : 'Waiting for Players...',
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  style: AuthButtonStyle.primary,
                                  onPressed: () => ref
                                      .read(onlineRoomProvider.notifier)
                                      .startRoom(),
                                ),
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Text(
                                'Waiting for the host to start the game...',
                                textAlign: TextAlign.center,
                                style: SplodeTextStyles.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),
                          AuthButton(
                            text: 'Leave Room',
                            icon: const Icon(Icons.exit_to_app_rounded),
                            style: AuthButtonStyle.secondary,
                            onPressed: () {
                              ref.read(onlineRoomProvider.notifier).leaveRoom();
                              context.pop();
                            },
                          ),
                        ],
                      ),
                    ),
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
