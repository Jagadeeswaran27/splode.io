import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';
import 'package:client/presentation/social/widgets/incoming_challenge_overlay.dart';

/// App-level shell connecting foreground lifecycle to the shared Go WebSocket,
/// rendering incoming/outgoing friend duel invites, and opening `/online/match`
/// when a friend duel is accepted from any screen.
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
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () =>
          ref.read(presenceChallengeProvider.notifier).setForeground(true),
      onPause: () =>
          ref.read(presenceChallengeProvider.notifier).setForeground(false),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep presence & challenge listener active whenever the app runs.
    ref.watch(presenceChallengeProvider.select((s) => s.matchStartSignal));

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
        final loc = widget.router.state.matchedLocation;
        if (loc != '/online/match' && loc != '/online/1v1') {
          widget.router.push('/online/match');
        }
      }
    });

    return Stack(
      children: [
        widget.child,
        const IncomingChallengeOverlay(),
      ],
    );
  }
}
