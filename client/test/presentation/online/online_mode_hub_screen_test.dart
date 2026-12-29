import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/online/screens/online_mode_hub_screen.dart';

List<Override> _overrides({bool isOnline = true}) => [
  connectivityProvider.overrideWith((ref) => Stream.value(isOnline)),
  userProfileProvider.overrideWith(
    (ref) => Future.value(
      UserProfile(
        id: 'u-1',
        username: 'Arun',
        isGuest: false,
        totalWins: 12,
        totalLosses: 8,
        blastPoints: 1240,
      ),
    ),
  ),
];

void main() {
  group('OnlineModeHubScreen Widget Tests', () {
    testWidgets('renders 1V1 and ROOM cards and navigates to /online/1v1', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/online',
        routes: [
          GoRoute(
            path: '/online',
            builder: (context, state) => const OnlineModeHubScreen(),
            routes: [
              GoRoute(
                path: '1v1',
                builder: (context, state) =>
                    const Scaffold(body: Center(child: Text('1V1 SCREEN'))),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('ONLINE MULTIPLAYER'), findsOneWidget);
      expect(find.text('ARUN'), findsOneWidget);
      expect(find.text('1240'), findsOneWidget);
      expect(find.text('1V1'), findsOneWidget);
      expect(find.text('LIVE'), findsNothing);
      expect(find.text('ROOM'), findsOneWidget);
      expect(find.text('SOON'), findsNothing);

      await tester.tap(find.text('1V1'));
      await tester.pumpAndSettle();

      expect(find.text('1V1 SCREEN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('navigates to /online/rooms when ROOM is tapped', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/online',
        routes: [
          GoRoute(
            path: '/online',
            builder: (context, state) => const OnlineModeHubScreen(),
            routes: [
              GoRoute(
                path: 'rooms',
                builder: (context, state) =>
                    const Scaffold(body: Center(child: Text('ROOMS SCREEN'))),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('ROOM'));
      await tester.pumpAndSettle();

      expect(find.text('ROOMS SCREEN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows OFFLINE and dash BP when offline with no profile', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectivityProvider.overrideWith((ref) => Stream.value(false)),
            userProfileProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(home: OnlineModeHubScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('PLAYER'), findsNothing);
      expect(find.text('1200'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final entry in <String, Size>{
      'Compact Mobile (iPhone SE)': const Size(320, 568),
      'Landscape Mobile (Short Screen)': const Size(800, 380),
    }.entries) {
      testWidgets('renders without overflow on ${entry.key}', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: const MaterialApp(home: OnlineModeHubScreen()),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }
  });
}
