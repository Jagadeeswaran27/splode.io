import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';

/// Floating top banner showing either an incoming casual duel invitation
/// (with Accept / Decline + live countdown) or a waiting pill for an outgoing one.
class IncomingChallengeOverlay extends ConsumerWidget {
  final bool suppressIncoming;
  final VoidCallback? onAcceptIncoming;

  const IncomingChallengeOverlay({
    super.key,
    this.suppressIncoming = false,
    this.onAcceptIncoming,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawInvite = ref.watch(
      presenceChallengeProvider.select((s) => s.incomingChallenge),
    );
    final invite = suppressIncoming ? null : rawInvite;
    final outgoing = ref.watch(
      presenceChallengeProvider.select((s) => s.outgoingChallenge),
    );

    if (invite == null && outgoing == null) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 0,
      left: 12,
      right: 12,
      child: SafeArea(
        bottom: false,
        child: Material(
          color: Colors.transparent,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: invite != null
                    ? _IncomingCard(
                        invite: invite,
                        onAccept: onAcceptIncoming ??
                            () => ref
                                .read(presenceChallengeProvider.notifier)
                                .respondIncoming(accept: true),
                        onDecline: () => ref
                            .read(presenceChallengeProvider.notifier)
                            .respondIncoming(accept: false),
                      )
                    : _OutgoingPill(
                        challenge: outgoing!,
                        onCancel: () => ref
                            .read(presenceChallengeProvider.notifier)
                            .cancelOutgoing(),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IncomingCard extends StatefulWidget {
  final ChallengeInvite invite;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _IncomingCard({
    required this.invite,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  State<_IncomingCard> createState() => _IncomingCardState();
}

class _IncomingCardState extends State<_IncomingCard> {
  Timer? _ticker;
  int _remainingSec = 0;

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _syncRemaining(),
    );
  }

  @override
  void didUpdateWidget(_IncomingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.invite.challengeId != widget.invite.challengeId) {
      _syncRemaining();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncRemaining() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remMs = widget.invite.expiresAtMs - nowMs;
    final sec = remMs <= 0 ? 0 : (remMs / 1000).ceil();
    if (mounted) setState(() => _remainingSec = sec);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: SplodeColors.teal.withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: SplodeColors.teal.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bolt_rounded,
              color: SplodeColors.teal,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${widget.invite.fromUsername} challenged you',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'CASUAL · ${widget.invite.boardLabel} · ${widget.invite.turnSeconds}s'
                  '${_remainingSec > 0 ? ' · ${_remainingSec}s' : ''}',
                  style: SplodeTextStyles.inter(
                    fontSize: 11,
                    color: SplodeColors.teal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            label: 'Decline challenge',
            button: true,
            child: IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white60),
              onPressed: widget.onDecline,
            ),
          ),
          Semantics(
            label: 'Accept challenge',
            button: true,
            child: IconButton(
              style: IconButton.styleFrom(
                backgroundColor: SplodeColors.teal.withValues(alpha: 0.2),
              ),
              icon: const Icon(Icons.check_rounded, color: SplodeColors.teal),
              onPressed: widget.onAccept,
            ),
          ),
        ],
      ),
    );
  }
}

class _OutgoingPill extends StatelessWidget {
  final OutgoingChallenge challenge;
  final VoidCallback onCancel;

  const _OutgoingPill({required this.challenge, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: SplodeColors.teal.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: SplodeColors.teal,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              'Duel invite sent (${challenge.rows}×${challenge.cols} · ${challenge.turnSeconds}s)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SplodeTextStyles.inter(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white70,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: const Size(0, 26),
            ),
            child: Text(
              'CANCEL',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
