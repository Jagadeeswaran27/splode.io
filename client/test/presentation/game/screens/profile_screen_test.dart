import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/game/screens/profile_screen.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class _StubSocialNotifier extends SocialNotifier {
  final SocialState _initial;

  _StubSocialNotifier(this._initial);

  @override
  SocialState build() => _initial;
}

UserProfile _profile({
  String username = 'Jagadeeswaran Muthusamy SuperLongName',
  bool isGuest = false,
  int wins = 2,
  int losses = 1,
  int bp = 1245,
}) => UserProfile(
  id: 'u1',
  username: username,
  isGuest: isGuest,
  totalWins: wins,
  totalLosses: losses,
  blastPoints: bp,
);

void main() {
  testWidgets(
    'handles long usernames, shows Win % and copies friend code on 320px',
    (tester) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((_) async => _profile()),
            socialProvider.overrideWith(
              () => _StubSocialNotifier(
                const SocialState(
                  snapshot: SocialSnapshot(myFriendCode: 'K7M9P2'),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final nameText = tester.widget<Text>(
        find.text('Jagadeeswaran Muthusamy SuperLongName'),
      );
      expect(nameText.textAlign, TextAlign.center);
      expect(nameText.maxLines, 2);
      expect(nameText.overflow, TextOverflow.ellipsis);

      expect(find.text('1245'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('ACTIVITY'), findsOneWidget);
      expect(find.text('PREFERENCES'), findsOneWidget);
      expect(find.text('SPL-K7M9P2'), findsOneWidget);

      await tester.tap(find.text('SPL-K7M9P2'));
      await tester.pump();
      expect(copiedText, 'SPL-K7M9P2');
      expect(find.text('Friend code copied!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('renders cleanly on landscape with dash win rate at 0 games', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProfileProvider.overrideWith(
            (_) async => _profile(
              username: 'VeryLongSingleTokenUsernameWithoutSpaces_1234',
              isGuest: true,
              wins: 0,
              losses: 0,
              bp: 99999,
            ),
          ),
          socialProvider.overrideWith(
            () => _StubSocialNotifier(const SocialState()),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Guest Account'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('99999'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows retryable error card when profile fails to load', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          userProfileProvider.overrideWith(
            (_) async => throw Exception('offline'),
          ),
          socialProvider.overrideWith(
            () => _StubSocialNotifier(const SocialState()),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text("Couldn't load profile"), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
