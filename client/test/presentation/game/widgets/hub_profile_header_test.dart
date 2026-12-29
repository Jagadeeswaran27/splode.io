import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/game/widgets/hub_profile_header.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('hides pulsing skeleton when offline while profile is loading', (
    tester,
  ) async {
    final pendingProfile = Completer<UserProfile?>();
    addTearDown(() {
      if (!pendingProfile.isCompleted) pendingProfile.complete(null);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((ref) => Stream.value(false)),
          userProfileProvider.overrideWith((ref) => pendingProfile.future),
          audioMutedProvider.overrideWithValue(false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HubProfileHeader()),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(HubProfileHeader),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows pulsing skeleton when online while profile is loading', (
    tester,
  ) async {
    final pendingProfile = Completer<UserProfile?>();
    addTearDown(() {
      if (!pendingProfile.isCompleted) pendingProfile.complete(null);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((ref) => Stream.value(true)),
          userProfileProvider.overrideWith((ref) => pendingProfile.future),
          audioMutedProvider.overrideWithValue(false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HubProfileHeader()),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(HubProfileHeader),
        matching: find.byType(FadeTransition),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows loaded profile and keeps mute toggle online', (
    tester,
  ) async {
    final profile = UserProfile(
      id: 'u-1',
      username: 'Maya',
      isGuest: false,
      totalWins: 4,
      totalLosses: 2,
      blastPoints: 1280,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((ref) => Stream.value(true)),
          userProfileProvider.overrideWith((ref) async => profile),
          audioMutedProvider.overrideWithValue(true),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HubProfileHeader()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Maya'), findsOneWidget);
    expect(find.text('1280 BP'), findsOneWidget);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
