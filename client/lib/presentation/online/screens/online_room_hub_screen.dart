import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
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
    final isLoading = roomState.phase == OnlineLobbyPhase.connecting;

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
                      OnlineCreateRoomCard(
                        isLoading: isLoading,
                        isOnline: isOnline,
                        onCreate: ({
                          required maxPlayers,
                          required rows,
                          required cols,
                          required turnSeconds,
                        }) {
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
