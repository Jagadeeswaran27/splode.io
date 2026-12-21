import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/screens/online_matchmaking_screen.dart';
import 'package:client/presentation/online/services/online_ws_service.dart';

class _FakeOnlineMatchNotifier extends OnlineMatchNotifier {
  OnlineMode? lastMode;
  OnlineGridOption? lastGrid;
  OnlineTimeControl? lastTimeControl;
  int cancelCalls = 0;

  _FakeOnlineMatchNotifier(Ref ref) : super(ref, OnlineWsService());

  @override
  Future<void> startQueue({
    required OnlineMode mode,
    required OnlineGridOption grid,
    required OnlineTimeControl timeControl,
  }) async {
    lastMode = mode;
    lastGrid = grid;
    lastTimeControl = timeControl;
    state = state.copyWith(
      phase: OnlineMatchPhase.queued,
      queueSize: 1,
      errorMessage: () => null,
    );
  }

  @override
  void cancelQueue() {
    cancelCalls++;
    state = state.copyWith(
      phase: OnlineMatchPhase.idle,
      queueSize: 0,
      errorMessage: () => null,
    );
  }
}

List<Override> _overrides({
  bool isOnline = true,
  void Function(_FakeOnlineMatchNotifier notifier)? onNotifierCreated,
}) => [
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
  onlineMatchProvider.overrideWith((ref) {
    final notifier = _FakeOnlineMatchNotifier(ref);
    onNotifierCreated?.call(notifier);
    return notifier;
  }),
];

void main() {
  group('online_queue_options helpers', () {
    test('searchWindowLabel matches backend expanding BP schedule', () {
      expect(searchWindowLabel(0), '±100 BP');
      expect(searchWindowLabel(5), '±200 BP');
      expect(searchWindowLabel(12), '±350 BP');
      expect(searchWindowLabel(22), '±500 BP');
      expect(searchWindowLabel(30), 'ANY BP');
    });

    test('formatElapsed formats mm:ss', () {
      expect(formatElapsed(0), '0:00');
      expect(formatElapsed(9), '0:09');
      expect(formatElapsed(75), '1:15');
    });
  });

  group('OnlineMatchmakingScreen Widget Tests', () {
    testWidgets('selects pool options, searches with VS view, and cancels', (
      tester,
    ) async {
      _FakeOnlineMatchNotifier? fake;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(onNotifierCreated: (n) => fake = n),
          child: const MaterialApp(home: OnlineMatchmakingScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('PLAY ONLINE'), findsOneWidget);
      expect(find.text('ARUN'), findsOneWidget);
      expect(find.text('1240'), findsOneWidget);
      expect(find.text('BP'), findsOneWidget);

      await tester.tap(find.text('Casual'));
      await tester.tap(find.text('6×4'));
      await tester.tap(find.text('15s'));
      await tester.pump();

      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake?.lastMode, OnlineMode.casual);
      expect(fake?.lastGrid, OnlineGridOption.small);
      expect(fake?.lastTimeControl, OnlineTimeControl.blitz);
      expect(find.text('Searching…'), findsOneWidget);
      expect(find.text('VS'), findsOneWidget);
      expect(find.text('CASUAL · 6×4 · 15s'), findsOneWidget);
      expect(find.text('±100 BP'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      expect(find.text('0:06'), findsOneWidget);
      expect(find.text('±200 BP'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fake?.cancelCalls, 1);
      expect(find.text('Play'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('handles rapid idle -> queued -> idle without duplicate keys', (
      tester,
    ) async {
      _FakeOnlineMatchNotifier? fake;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(onNotifierCreated: (n) => fake = n),
          child: const MaterialApp(home: OnlineMatchmakingScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(milliseconds: 50));
      fake?.cancelQueue();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Play'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('blocks search when offline', (tester) async {
      _FakeOnlineMatchNotifier? fake;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(
            isOnline: false,
            onNotifierCreated: (n) => fake = n,
          ),
          child: const MaterialApp(home: OnlineMatchmakingScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Offline'), findsOneWidget);
      await tester.tap(find.text('Offline'));
      await tester.pump();

      expect(fake?.lastMode, isNull);
      expect(find.text('Searching…'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    const viewports = <String, Size>{
      'Compact Mobile (iPhone SE)': Size(320, 568),
      'Standard Mobile (iPhone 14)': Size(390, 844),
      'Landscape Mobile (Short Screen)': Size(800, 380),
      'Tablet Portrait (iPad Mini)': Size(768, 1024),
      'Desktop / Tablet Landscape': Size(1280, 800),
    };

    for (final entry in viewports.entries) {
      testWidgets('renders without overflow on ${entry.key}', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(),
            child: const MaterialApp(home: OnlineMatchmakingScreen()),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }
  });
}
