import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/screens/auth_screen.dart';

class _FakeGoTrueClient implements GoTrueClient {
  final StreamController<AuthState> _controller =
      StreamController<AuthState>.broadcast();
  User? _currentUser;
  int signInAnonymouslyCalls = 0;
  int signOutCalls = 0;

  @override
  Stream<AuthState> get onAuthStateChange => _controller.stream;

  @override
  User? get currentUser => _currentUser;

  void emitAuth(AuthChangeEvent event, Session? session) {
    _currentUser = session?.user;
    _controller.add(AuthState(event, session));
  }

  @override
  Future<AuthResponse> signInAnonymously({
    Map<String, dynamic>? data,
    String? captchaToken,
  }) async {
    signInAnonymouslyCalls++;
    return AuthResponse();
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOutCalls++;
  }

  Future<void> close() => _controller.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSupabaseClient implements SupabaseClient {
  @override
  final GoTrueClient auth;

  _FakeSupabaseClient(this.auth);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User _makeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-26T00:00:00.000Z',
);

Session _makeSession(User user) => Session(
  accessToken: 'access-${user.id}',
  tokenType: 'bearer',
  user: user,
);

void main() {
  late _FakeGoTrueClient auth;
  late _FakeSupabaseClient client;
  late ProviderContainer container;

  setUp(() {
    auth = _FakeGoTrueClient();
    client = _FakeSupabaseClient(auth);
    container = ProviderContainer(
      overrides: [supabaseClientProvider.overrideWithValue(client)],
    );
  });

  tearDown(() async {
    container.dispose();
    await auth.close();
  });

  test('currentUserProvider falls back to auth.currentUser before stream emits',
      () {
    final user = _makeUser('u-initial');
    auth._currentUser = user;

    expect(container.read(currentUserProvider)?.id, 'u-initial');
  });

  test('authStateProvider and currentUserProvider react to login and logout',
      () async {
    final seen = <String?>[];
    final sub = container.listen<User?>(
      currentUserProvider,
      (prev, next) => seen.add(next?.id),
      fireImmediately: true,
    );
    addTearDown(sub.close);

    final user = _makeUser('u-123');
    auth.emitAuth(AuthChangeEvent.signedIn, _makeSession(user));
    await pumpEventQueue();

    auth.emitAuth(AuthChangeEvent.signedOut, null);
    await pumpEventQueue();

    expect(container.read(authStateProvider).value?.event, AuthChangeEvent.signedOut);
    expect(container.read(currentUserProvider), isNull);
    expect(seen, [null, 'u-123', null]);
  });

  test('authLogicProvider delegates signInAnonymously and signOut', () async {
    final logic = container.read(authLogicProvider);

    await logic.signInAnonymously();
    await logic.signOut();

    expect(auth.signInAnonymouslyCalls, 1);
    expect(auth.signOutCalls, 1);
  });

  group('friendlyAuthError', () {
    const offlineMsg =
        'No internet connection. Please check your network and try again.';

    test('maps socket, timeout, and retryable fetch errors to offline copy', () {
      expect(
        friendlyAuthError(const SocketException('Network is unreachable')),
        offlineMsg,
      );
      expect(
        friendlyAuthError(TimeoutException('timed out')),
        offlineMsg,
      );
      expect(
        friendlyAuthError(
          AuthRetryableFetchException(
            message:
                'ClientException with SocketException: Connection failed '
                '(OS Error: Network is unreachable, errno = 101)',
          ),
        ),
        offlineMsg,
      );
      expect(
        friendlyAuthError(
          const AuthException(
            'ClientException with SocketException: Failed host lookup',
          ),
        ),
        offlineMsg,
      );
    });

    test('preserves readable AuthException messages and hides raw errors', () {
      expect(
        friendlyAuthError(const AuthException('Invalid login credentials')),
        'Invalid login credentials',
      );
      expect(
        friendlyAuthError(const AuthException('Database error saving new user')),
        'Could not finish creating your account. Please try again.',
      );
      expect(
        friendlyAuthError(StateError('internal stack detail')),
        'Sign-in failed. Please try again.',
      );
    });
  });
}
