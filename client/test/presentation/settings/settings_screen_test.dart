import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/push_notification_service.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/settings/providers/notification_prefs_provider.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';
import 'package:client/presentation/settings/screens/settings_screen.dart';
import 'package:client/presentation/settings/widgets/chain_speed_preview.dart';
import 'package:client/presentation/settings/widgets/splode_orb_toggle.dart';

class _StubNotificationPrefsNotifier extends NotificationPrefsNotifier {
  final NotificationPermissionStatus initialPermission;
  final VoidCallback? onEnable;

  _StubNotificationPrefsNotifier({
    this.initialPermission = NotificationPermissionStatus.granted,
    this.onEnable,
  });

  @override
  NotificationPrefs build() =>
      NotificationPrefs(permissionStatus: initialPermission);

  @override
  Future<void> refreshPermissionStatus() async {}

  @override
  Future<void> enableNotifications() async {
    onEnable?.call();
  }

  void grantPermission() {
    state = state.copyWith(
      permissionStatus: NotificationPermissionStatus.granted,
    );
  }

  @override
  Future<void> setFriendRequests(bool enabled) async {
    if (!state.isPermissionGranted) return;
    state = state.copyWith(friendRequests: enabled);
  }

  @override
  Future<void> setMatchInvites(bool enabled) async {
    if (!state.isPermissionGranted) return;
    state = state.copyWith(matchInvites: enabled);
  }
}

class _FakeAuthLogic implements AuthLogic {
  final Future<GoogleLinkOutcome> Function(String webClientId) onLink;
  final Future<void> Function()? onDelete;

  _FakeAuthLogic({required this.onLink, this.onDelete});

  @override
  Future<GoogleLinkOutcome> linkGuestWithGoogle({required String webClientId}) {
    return onLink(webClientId);
  }

  @override
  Future<void> signInAnonymously() async {}

  @override
  Future<void> signInWithGoogle({required String webClientId}) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() async {
    await onDelete?.call();
  }
}

User _fakeUser({
  required bool isAnonymous,
  String? email,
  List<UserIdentity>? identities,
}) {
  return User(
    id: 'user-1',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
    isAnonymous: isAnonymous,
    email: email,
    identities: identities,
  );
}

UserProfile _fakeProfile({required bool isGuest}) {
  return UserProfile(
    id: 'user-1',
    username: 'Tester',
    isGuest: isGuest,
    totalWins: 3,
    totalLosses: 1,
    blastPoints: 1200,
  );
}

Widget _wrapWithScope({
  required User? user,
  required UserProfile? profile,
  AuthLogic? authLogic,
  Size surfaceSize = const Size(390, 844),
  ProviderContainer? container,
}) {
  final overrides = [
    currentUserProvider.overrideWithValue(user),
    userProfileProvider.overrideWith((_) async => profile),
    notificationPrefsProvider.overrideWith(_StubNotificationPrefsNotifier.new),
    if (authLogic != null) authLogicProvider.overrideWithValue(authLogic),
  ];
  final body = MediaQuery(
    data: MediaQueryData(size: surfaceSize),
    child: const MaterialApp(home: SettingsScreen()),
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: body);
  }
  return ProviderScope(overrides: overrides, child: body);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SplodeHaptics.enabled = true;
    dotenv.loadFromString(envString: 'GOOGLE_WEB_CLIENT_ID=test-client-id');
  });

  testWidgets('guest sees transfer card and silent cancel shows no toast', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final auth = _FakeAuthLogic(
      onLink: (_) async => GoogleLinkOutcome.canceled,
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: true),
        profile: _fakeProfile(isGuest: true),
        authLogic: auth,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ACCOUNT TRANSFER'), findsOneWidget);
    expect(find.text('GUEST ONLY'), findsNothing);
    expect(find.text('CONNECTED SOCIAL'), findsNothing);
    expect(find.text('COMING SOON'), findsNothing);

    await tester.tap(find.text('TRANSFER WITH GOOGLE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Account Already Linked'), findsNothing);
  });

  testWidgets('already-linked Google account shows Option A dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final auth = _FakeAuthLogic(
      onLink: (_) async => throw const GoogleAccountAlreadyLinkedException(),
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: true),
        profile: _fakeProfile(isGuest: true),
        authLogic: auth,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('TRANSFER WITH GOOGLE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Account Already Linked'), findsOneWidget);
    expect(find.text('GOT IT'), findsOneWidget);
  });

  testWidgets('successful Google link shows success snackbar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final auth = _FakeAuthLogic(
      onLink: (_) async => GoogleLinkOutcome.linked,
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: true),
        profile: _fakeProfile(isGuest: true),
        authLogic: auth,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('TRANSFER WITH GOOGLE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Account linked to Google!'), findsOneWidget);
  });

  testWidgets('linked Google user hides transfer card and shows checkmark', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final user = _fakeUser(
      isAnonymous: false,
      email: 'player@splode.io',
      identities: const [
        UserIdentity(
          id: 'id-1',
          userId: 'user-1',
          identityData: {},
          identityId: 'gid-1',
          provider: 'google',
          createdAt: '2026-01-01T00:00:00Z',
          lastSignInAt: '2026-01-01T00:00:00Z',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: user,
        profile: _fakeProfile(isGuest: false),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ACCOUNT TRANSFER'), findsNothing);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
    expect(find.text('LINKED'), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('player@splode.io'), findsOneWidget);
  });

  testWidgets('toggles and chain speed selector update settingsProvider', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_fakeUser(isAnonymous: false)),
        userProfileProvider.overrideWith(
          (_) async => _fakeProfile(isGuest: false),
        ),
        notificationPrefsProvider.overrideWith(
          _StubNotificationPrefsNotifier.new,
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: false),
        profile: _fakeProfile(isGuest: false),
        surfaceSize: const Size(390, 1200),
        container: container,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final toggles = find.byType(SplodeOrbToggle);
    // Order: Master Audio, Haptics, Online Emotes, + 3 disabled notification toggles
    await tester.tap(toggles.at(0));
    await tester.tap(toggles.at(1));
    await tester.tap(toggles.at(2));
    await tester.tap(find.text('FAST'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    final preview = find.byType(ChainSpeedPreview);
    expect(preview, findsOneWidget);
    await tester.tap(preview);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);

    final settings = container.read(settingsProvider);
    expect(settings.isMuted, isTrue);
    expect(settings.hapticsEnabled, isFalse);
    expect(settings.emotesEnabled, isFalse);
    expect(settings.chainSpeed, ChainAnimationSpeed.fast);
  });

  testWidgets('renders cleanly on landscape without overflow', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: true),
        profile: _fakeProfile(isGuest: true),
        surfaceSize: const Size(844, 390),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('AUDIO'), findsOneWidget);
    expect(find.text('NOTIFICATIONS'), findsOneWidget);
  });

  testWidgets(
    'disables notification toggles when OS permission is denied and calls enable',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var enableTapped = false;
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(_fakeUser(isAnonymous: false)),
          userProfileProvider.overrideWith(
            (_) async => _fakeProfile(isGuest: false),
          ),
          notificationPrefsProvider.overrideWith(
            () => _StubNotificationPrefsNotifier(
              initialPermission: NotificationPermissionStatus.denied,
              onEnable: () => enableTapped = true,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _wrapWithScope(
          user: _fakeUser(isAnonymous: false),
          profile: _fakeProfile(isGuest: false),
          surfaceSize: const Size(390, 1200),
          container: container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Notifications Off'), findsOneWidget);
      expect(find.text('OPEN SETTINGS'), findsOneWidget);

      final toggles = tester.widgetList<SplodeOrbToggle>(
        find.byType(SplodeOrbToggle),
      );
      final notificationToggles = toggles.toList().sublist(3);
      expect(notificationToggles.length, 2);
      expect(notificationToggles.every((t) => !t.enabled), isTrue);

      await tester.tap(find.text('OPEN SETTINGS'));
      await tester.pump();
      expect(enableTapped, isTrue);
    },
  );

  testWidgets(
    'shows ENABLE for notDetermined and re-enables toggles once granted',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late _StubNotificationPrefsNotifier stub;
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(_fakeUser(isAnonymous: false)),
          userProfileProvider.overrideWith(
            (_) async => _fakeProfile(isGuest: false),
          ),
          notificationPrefsProvider.overrideWith(() {
            stub = _StubNotificationPrefsNotifier(
              initialPermission: NotificationPermissionStatus.notDetermined,
            );
            return stub;
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        _wrapWithScope(
          user: _fakeUser(isAnonymous: false),
          profile: _fakeProfile(isGuest: false),
          surfaceSize: const Size(390, 1200),
          container: container,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ENABLE'), findsOneWidget);
      expect(
        tester
            .widgetList<SplodeOrbToggle>(find.byType(SplodeOrbToggle))
            .toList()
            .sublist(3)
            .every((t) => !t.enabled),
        isTrue,
      );

      stub.grantPermission();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Notifications Off'), findsNothing);
      expect(
        tester
            .widgetList<SplodeOrbToggle>(find.byType(SplodeOrbToggle))
            .toList()
            .sublist(3)
            .every((t) => t.enabled),
        isTrue,
      );
    },
  );

  testWidgets('google user must type DELETE to enable account deletion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var deleted = false;
    final auth = _FakeAuthLogic(
      onLink: (_) async => GoogleLinkOutcome.canceled,
      onDelete: () async => deleted = true,
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: false, email: 'player@splode.io'),
        profile: _fakeProfile(isGuest: false),
        authLogic: auth,
        surfaceSize: const Size(390, 1400),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Delete Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Delete Account?'), findsOneWidget);
    expect(find.text('Type DELETE to confirm'), findsOneWidget);

    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pump();
    expect(deleted, isFalse);

    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(deleted, isTrue);
  });

  testWidgets('guest account deletes with single confirm step', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var deleted = false;
    final deleteCompleter = Completer<void>();
    final auth = _FakeAuthLogic(
      onLink: (_) async => GoogleLinkOutcome.canceled,
      onDelete: () async {
        await deleteCompleter.future;
        deleted = true;
      },
    );

    await tester.pumpWidget(
      _wrapWithScope(
        user: _fakeUser(isAnonymous: true),
        profile: _fakeProfile(isGuest: true),
        authLogic: auth,
        surfaceSize: const Size(390, 1400),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Delete Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Delete Guest Account?'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Deleting Account…'), findsOneWidget);
    expect(deleted, isFalse);

    deleteCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Deleting Account…'), findsNothing);
    expect(deleted, isTrue);
  });
}
