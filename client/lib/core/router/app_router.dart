import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/router/router_refresh_stream.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/domain/models/tutorial_module.dart';
import 'package:client/presentation/auth/screens/auth_screen.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/game/providers/tutorial_progress_provider.dart';
import 'package:client/presentation/game/screens/ai_difficulty_selection_screen.dart';
import 'package:client/presentation/game/screens/battle_archive_screen.dart';
import 'package:client/presentation/game/screens/bot_match_replay_screen.dart';
import 'package:client/presentation/game/screens/profile_screen.dart';
import 'package:client/presentation/game/screens/layout_selection_screen.dart';
import 'package:client/presentation/game/screens/local_match_screen.dart';
import 'package:client/presentation/game/screens/offline_match_setup_screen.dart';
import 'package:client/presentation/game/screens/tutorial_list_screen.dart';
import 'package:client/presentation/game/screens/tutorial_screen.dart';
import 'package:client/presentation/online/screens/online_match_replay_screen.dart';
import 'package:client/presentation/online/screens/online_match_screen.dart';
import 'package:client/presentation/online/screens/online_matchmaking_screen.dart';
import 'package:client/presentation/online/screens/online_mode_hub_screen.dart';
import 'package:client/presentation/online/screens/online_room_hub_screen.dart';
import 'package:client/presentation/online/screens/online_room_lobby_screen.dart';
import 'package:client/presentation/settings/screens/settings_screen.dart';
import 'package:client/presentation/social/screens/friends_screen.dart';

/// Provider for the application's GoRouter instance.
/// It uses a refreshListenable to handle auth redirects dynamically.
final goRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.read(supabaseClientProvider).auth;
  return GoRouter(
    initialLocation: '/',
    refreshListenable: GoRouterRefreshStream(auth.onAuthStateChange),
    redirect: (context, state) async {
      final session = auth.currentSession;
      final isAuth = session != null;
      final isGoingToAuth = state.matchedLocation == '/';

      // Reuse cached connectivity state so taps navigate instantly; only probe
      // directly if the stream has not emitted yet (e.g., cold start).
      final isOnline = ref.read(connectivityProvider).value ??
          await InternetConnection().hasInternetAccess;

      // If offline and trying to go to Auth, bypass to Menu
      if (!isOnline && isGoingToAuth) {
        return '/menu';
      }

      // If offline, allow unauthenticated access to the game
      if (!isOnline) {
        return null;
      }

      // Redirect unauthenticated users to the auth screen (when online)
      if (!isAuth && !isGoingToAuth) {
        return '/';
      }

      // Redirect authenticated users away from the auth screen
      if (isAuth && isGoingToAuth) {
        return '/menu';
      }

      // No redirect needed
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        name: 'auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/menu',
        name: 'menu',
        builder: (context, state) => const LayoutSelectionScreen(),
      ),
      GoRoute(
        path: '/offline_setup',
        name: 'offline_setup',
        builder: (context, state) => const OfflineMatchSetupScreen(),
      ),
      GoRoute(
        path: '/local_match',
        name: 'local_match',
        builder: (context, state) => const LocalMatchScreen(),
      ),
      GoRoute(
        path: '/bot_setup',
        name: 'bot_setup',
        builder: (context, state) => const AiDifficultySelectionScreen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
        routes: [
          GoRoute(
            path: 'archive',
            name: 'battle_archive',
            builder: (context, state) => const BattleArchiveScreen(),
          ),
          GoRoute(
            path: 'friends',
            name: 'friends',
            builder: (context, state) {
              final rawTab = state.uri.queryParameters['tab'];
              final initialTab = FriendsTab.values.firstWhere(
                (t) => t.name == rawTab,
                orElse: () => FriendsTab.friends,
              );
              return FriendsScreen(initialTab: initialTab);
            },
          ),
          GoRoute(
            path: 'settings',
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: 'replay',
            name: 'online_replay',
            builder: (context, state) => OnlineMatchReplayScreen(
              match: state.extra is OnlineHistoryMatch
                  ? state.extra as OnlineHistoryMatch
                  : null,
            ),
          ),
          GoRoute(
            path: 'bot_replay',
            name: 'bot_replay',
            builder: (context, state) => BotMatchReplayScreen(
              record: state.extra is BotMatchRecord
                  ? state.extra as BotMatchRecord
                  : null,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/online',
        name: 'online',
        builder: (context, state) => const OnlineModeHubScreen(),
        routes: [
          GoRoute(
            path: '1v1',
            name: 'online_1v1',
            builder: (context, state) => const OnlineMatchmakingScreen(),
          ),
          GoRoute(
            path: 'rooms',
            name: 'online_rooms',
            builder: (context, state) => const OnlineRoomHubScreen(),
            routes: [
              GoRoute(
                path: 'lobby',
                name: 'online_room_lobby',
                builder: (context, state) => const OnlineRoomLobbyScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'match',
            name: 'online_match',
            builder: (context, state) => const OnlineMatchScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/tutorial',
        name: 'tutorial',
        builder: (context, state) => const TutorialListScreen(),
        routes: [
          GoRoute(
            path: 'play',
            name: 'tutorial_play',
            builder: (context, state) {
              final module = state.extra is TutorialModule
                  ? (state.extra as TutorialModule)
                  : TutorialModule.fromId(state.extra as String?);
              final isUnlocked = ref
                  .read(tutorialProgressProvider.notifier)
                  .isUnlocked(module);
              if (!isUnlocked) {
                return const TutorialListScreen();
              }
              return TutorialScreen(module: module);
            },
          ),
        ],
      ),
    ],
  );
});
