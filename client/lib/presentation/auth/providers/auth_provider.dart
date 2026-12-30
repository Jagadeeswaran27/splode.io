import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart' as gsi;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/services/backend_api_client.dart';
import 'package:client/data/services/push_notification_service.dart';

/// Outcome of attempting to link a guest account to Google.
enum GoogleLinkOutcome { linked, canceled }

/// Thrown when the selected Google account is already attached to another user.
class GoogleAccountAlreadyLinkedException implements Exception {
  const GoogleAccountAlreadyLinkedException();
}

/// Provides a stream of AuthState changes from Supabase.
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(supabaseClientProvider).auth.onAuthStateChange;
});

/// Provides the currently authenticated Supabase User, or null if logged out.
final currentUserProvider = Provider<User?>((ref) {
  // Watch the auth state stream to trigger rebuilds on login/logout
  final authState = ref.watch(authStateProvider).value;
  return authState?.session?.user ??
      ref.read(supabaseClientProvider).auth.currentUser;
});

/// Provides access to authentication actions (signIn, signOut, deleteAccount, etc.)
final authLogicProvider = Provider<AuthLogic>((ref) {
  return AuthLogic(
    client: ref.watch(supabaseClientProvider),
    onBeforeSignOut: () =>
        ref.read(pushNotificationServiceProvider).clearCurrentToken(),
    onDeleteAccount: () =>
        ref.read(backendApiClientProvider).deleteAccount(),
  );
});

class AuthLogic {
  final SupabaseClient _supabase;
  final Future<void> Function()? _onBeforeSignOut;
  final Future<void> Function()? _onDeleteAccount;

  AuthLogic({
    required SupabaseClient client,
    this._onBeforeSignOut,
    this._onDeleteAccount,
  }) : _supabase = client;

  /// Signs the user in using Google Auth via native sheet.
  Future<void> signInWithGoogle({required String webClientId}) async {
    // 1. Initialize the singleton
    await gsi.GoogleSignIn.instance.initialize(serverClientId: webClientId);

    // 2. Ensure we start fresh
    await gsi.GoogleSignIn.instance.signOut();

    // 3. Authenticate
    final gsi.GoogleSignInAccount googleUser = await gsi.GoogleSignIn.instance
        .authenticate();

    // 4. Retrieve tokens
    final gsi.GoogleSignInAuthentication googleAuth = googleUser.authentication;
    final idToken = googleAuth.idToken;

    if (idToken == null) {
      throw 'No ID Token found.';
    }

    await _supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }

  /// Links the active anonymous (Guest) account to a Google account in place,
  /// preserving the user's UUID, Blast Points, history, and friends.
  ///
  /// Returns [GoogleLinkOutcome.canceled] if the user dismisses the picker.
  /// Throws [GoogleAccountAlreadyLinkedException] if that Google account is
  /// already linked to a different Splode account.
  Future<GoogleLinkOutcome> linkGuestWithGoogle({
    required String webClientId,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null || !user.isAnonymous) {
      throw const AuthException('No active guest session to transfer.');
    }

    await gsi.GoogleSignIn.instance.initialize(serverClientId: webClientId);
    await gsi.GoogleSignIn.instance.signOut();

    final gsi.GoogleSignInAccount googleUser;
    try {
      googleUser = await gsi.GoogleSignIn.instance.authenticate();
    } on gsi.GoogleSignInException catch (e) {
      if (e.code == gsi.GoogleSignInExceptionCode.canceled) {
        return GoogleLinkOutcome.canceled;
      }
      rethrow;
    }

    final idToken = googleUser.authentication.idToken;
    if (idToken == null) {
      throw 'No ID Token found.';
    }

    try {
      await _supabase.auth.linkIdentityWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      return GoogleLinkOutcome.linked;
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (e.code == 'identity_already_exists' ||
          msg.contains('already linked') ||
          msg.contains('already exists')) {
        throw const GoogleAccountAlreadyLinkedException();
      }
      rethrow;
    }
  }

  /// Signs the user in anonymously (Guest Mode).
  /// This creates a permanent, real user in Supabase but without credentials.
  /// A row will automatically be created in the `profiles` table via triggers.
  Future<void> signInAnonymously() async {
    await _supabase.auth.signInAnonymously();
  }

  /// Signs the user out after clearing this device's push token.
  Future<void> signOut() async {
    await _onBeforeSignOut?.call();
    await _supabase.auth.signOut();
  }

  /// Permanently deletes the account server-side, then clears the local session.
  Future<void> deleteAccount() async {
    final deleter = _onDeleteAccount;
    if (deleter == null) {
      throw StateError('Account deletion is not configured.');
    }
    await deleter();
    await _supabase.auth.signOut(scope: SignOutScope.local);
  }
}
