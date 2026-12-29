import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/data/services/push_notification_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/splode_dialog.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';
import 'package:client/presentation/social/widgets/incoming_challenge_overlay.dart';

/// App-level shell connecting foreground lifecycle to the shared Go WebSocket,
/// syncing Android FCM device tokens, routing notification taps, and rendering
/// incoming/outgoing friend duel invites.
class SocialRealtimeHost extends ConsumerStatefulWidget {
  final GoRouter router;
  final Widget child;

  const SocialRealtimeHost({
    super.key,
    required this.router,
    required this.child,
  });

  @override
  ConsumerState<SocialRealtimeHost> createState() => _SocialRealtimeHostState();
}

class _SocialRealtimeHostState extends ConsumerState<SocialRealtimeHost> {
  static const _leaveOnDuelRoutes = {
    '/local_match',
    '/tutorial/play',
    '/online/rooms/lobby',
  };
  static const _quietPushRoutes = {
    '/profile/friends',
    '/online/match',
    '/local_match',
    '/tutorial/play',
  };

  late final AppLifecycleListener _lifecycle;
  StreamSubscription<PushTapEvent>? _pushTapSub;
  StreamSubscription<PushForegroundEvent>? _pushForegroundSub;
  VoidCallback? _cancelPendingRoute;
  String _currentPath = '/';
  String? _lastSyncedPushUserId;
  bool _confirmingAccept = false;

  String get _resolvedPath {
    final config = widget.router.routerDelegate.currentConfiguration;
    return config.isEmpty ? '/' : config.uri.path;
  }

  void _syncRoutePath() {
    final next = _resolvedPath;
    if (next == _currentPath || !mounted) return;
    Future.microtask(() {
      if (mounted && _currentPath != next) {
        setState(() => _currentPath = next);
        _maybeSyncPushToken();
      }
    });
  }

  void _maybeSyncPushToken() {
    if (!mounted) return;
    if (_resolvedPath == '/') return;
    final user = ref.read(currentUserProvider);
    if (user == null || _lastSyncedPushUserId == user.id) return;
    _lastSyncedPushUserId = user.id;
    unawaited(
      ref
          .read(pushNotificationServiceProvider)
          .syncTokenForUser(user.id, requestOsPermission: true),
    );
  }

  @override
  void initState() {
    super.initState();
    _currentPath = _resolvedPath;
    widget.router.routerDelegate.addListener(_syncRoutePath);
    _lifecycle = AppLifecycleListener(
      onResume: () =>
          ref.read(presenceChallengeProvider.notifier).setForeground(true),
      onPause: () =>
          ref.read(presenceChallengeProvider.notifier).setForeground(false),
    );

    Future.microtask(() {
      if (!mounted) return;
      final push = ref.read(pushNotificationServiceProvider);
      _pushTapSub = push.onTap.listen(_handlePushTap);
      _pushForegroundSub = push.onForegroundMessage.listen(
        _handleForegroundPush,
      );
      _maybeSyncPushToken();
    });
  }

  void _handleForegroundPush(PushForegroundEvent event) {
    if (!mounted) return;
    if (event.type != 'friend_request' && event.type != 'friend_accept') return;
    if (_quietPushRoutes.contains(_resolvedPath)) return;

    final messengerContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    if (messengerContext == null || !messengerContext.mounted) return;
    SplodeSnackbar.show(
      context: messengerContext,
      message: event.body,
      type: SnackbarType.info,
    );
  }

  Future<void> _handleAcceptIncoming() async {
    if (_confirmingAccept) return;
    final path = _resolvedPath;
    final navContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    final isLocalActive =
        path == '/local_match' &&
        ref.read(gameStateProvider).turnCount > 0 &&
        !ref.read(gameStateProvider).isGameOver;

    String? title;
    String? message;
    if (isLocalActive) {
      title = 'Leave Current Match?';
      message = 'Accepting this duel will abandon your current match.';
    } else if (path == '/tutorial/play') {
      title = 'Leave Tutorial?';
      message =
          'Accepting this duel will leave the tutorial. You can restart it anytime.';
    } else if (path == '/online/rooms/lobby') {
      title = 'Leave Room Lobby?';
      message = 'Accepting this duel will leave your current room lobby.';
    }

    if (title != null && navContext != null && navContext.mounted) {
      _confirmingAccept = true;
      try {
        final confirmed = await showSplodeConfirmDialog(
          context: navContext,
          title: title,
          message: message!,
          confirmLabel: 'JOIN DUEL',
          confirmColor: SplodeColors.teal,
        );
        if (!confirmed || !mounted) return;
      } finally {
        _confirmingAccept = false;
      }
    }

    if (isLocalActive) {
      ref.read(gameStateProvider.notifier).quitGame();
    }
    ref.read(presenceChallengeProvider.notifier).respondIncoming(accept: true);
  }

  void _handlePushTap(PushTapEvent event) {
    if (!mounted) return;
    switch (event.type) {
      case 'friend_request':
        _openFriendsTab('requests');
      case 'friend_accept':
        _openFriendsTab('friends');
      case 'challenge_invite':
        ref.read(presenceChallengeProvider.notifier).setForeground(true);
    }
  }

  void _openFriendsTab(String tab) {
    final target = '/profile/friends?tab=$tab';
    final delegate = widget.router.routerDelegate;
    final config = delegate.currentConfiguration;
    final currentPath = config.isEmpty ? '/' : config.uri.path;

    // On cold start, wait until GoRouter resolves '/' -> '/menu' before pushing
    // so both the app-bar back icon and Android system back return to '/menu'.
    if (currentPath == '/') {
      _cancelPendingRoute?.call();
      void onRouteChanged() {
        final nextConfig = delegate.currentConfiguration;
        final nextPath = nextConfig.isEmpty ? '/' : nextConfig.uri.path;
        if (nextPath == '/' || !mounted) return;
        _cancelPendingRoute?.call();
        if (ref.read(currentUserProvider) == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (nextPath == '/profile/friends') {
            widget.router.replace(target);
          } else {
            widget.router.push(target);
          }
        });
      }

      _cancelPendingRoute = () {
        delegate.removeListener(onRouteChanged);
        _cancelPendingRoute = null;
      };
      delegate.addListener(onRouteChanged);
      return;
    }

    if (currentPath == '/profile/friends') {
      widget.router.replace(target);
    } else {
      widget.router.push(target);
    }
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_syncRoutePath);
    _cancelPendingRoute?.call();
    _pushTapSub?.cancel();
    _pushForegroundSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep presence & challenge listener active whenever the app runs.
    ref.watch(presenceChallengeProvider.select((s) => s.matchStartSignal));

    // Suppress incoming duel banners during active Ranked VS Bot or online matches.
    final isInRankedBotMatch =
        _currentPath == '/local_match' &&
        ref.watch(matchConfigProvider.select((c) => c.isRanked)) &&
        ref.watch(
          gameStateProvider.select((s) => s.turnCount > 0 && !s.isGameOver),
        );
    final suppressIncoming =
        isInRankedBotMatch || _currentPath == '/online/match';

    ref.listen(currentUserProvider, (prev, next) {
      if (next == null) {
        _lastSyncedPushUserId = null;
        return;
      }
      if (next.id != prev?.id) {
        _maybeSyncPushToken();
      }
    });

    ref.listen<PresenceChallengeState>(presenceChallengeProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        final messengerContext =
            widget.router.routerDelegate.navigatorKey.currentContext;
        if (messengerContext != null && messengerContext.mounted) {
          SplodeSnackbar.show(
            context: messengerContext,
            message: next.noticeMessage!,
            type: SnackbarType.info,
          );
        }
        ref.read(presenceChallengeProvider.notifier).clearNotice();
      }

      if (prev != null && next.matchStartSignal > prev.matchStartSignal) {
        final loc = _resolvedPath;
        if (_leaveOnDuelRoutes.contains(loc)) {
          widget.router.go('/menu');
          Future.microtask(() {
            if (mounted) widget.router.push('/online/match');
          });
        } else if (loc != '/online/match' && loc != '/online/1v1') {
          widget.router.push('/online/match');
        }
      }
    });

    return Stack(
      children: [
        widget.child,
        IncomingChallengeOverlay(
          suppressIncoming: suppressIncoming,
          onAcceptIncoming: _handleAcceptIncoming,
        ),
      ],
    );
  }
}
