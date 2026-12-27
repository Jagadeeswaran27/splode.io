import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/splode_segmented_control.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';

/// Opens a modal sheet to configure and send a strictly casual friend duel.
Future<void> showChallengeFriendSheet(
  BuildContext context, {
  required String friendUserId,
  required String friendName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => ChallengeFriendSheet(
      friendUserId: friendUserId,
      friendName: friendName,
    ),
  );
}

class ChallengeFriendSheet extends ConsumerStatefulWidget {
  final String friendUserId;
  final String friendName;

  const ChallengeFriendSheet({
    super.key,
    required this.friendUserId,
    required this.friendName,
  });

  @override
  ConsumerState<ChallengeFriendSheet> createState() =>
      _ChallengeFriendSheetState();
}

class _ChallengeFriendSheetState extends ConsumerState<ChallengeFriendSheet> {
  OnlineGridOption _grid = OnlineGridOption.medium;
  OnlineTimeControl _timeControl = OnlineTimeControl.rapid;
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    await ref
        .read(presenceChallengeProvider.notifier)
        .sendChallenge(
          targetUserId: widget.friendUserId,
          rows: _grid.rows,
          cols: _grid.cols,
          turnSeconds: _timeControl.seconds,
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: BoxDecoration(
        color: SplodeColors.dialogBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SplodeColors.teal.withValues(alpha: 0.35)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CHALLENGE ${widget.friendName.toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SplodeTextStyles.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'CASUAL · UNRATED · NO BP STAKES',
                        style: SplodeTextStyles.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: SplodeColors.teal,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'BOARD SIZE',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white54,
                letterSpacing: 1.8,
              ),
            ),
            const SizedBox(height: 8),
            SplodeSegmentedControl<OnlineGridOption>(
              compact: true,
              accent: SplodeColors.teal,
              items: [
                for (final option in OnlineGridOption.values)
                  SplodeSegmentItem(
                    value: option,
                    label: option.label,
                    subtitle: option.tag,
                  ),
              ],
              selected: _grid,
              onChanged: (v) => setState(() => _grid = v),
            ),
            const SizedBox(height: 14),
            Text(
              'TURN CLOCK',
              style: SplodeTextStyles.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white54,
                letterSpacing: 1.8,
              ),
            ),
            const SizedBox(height: 8),
            SplodeSegmentedControl<OnlineTimeControl>(
              compact: true,
              accent: SplodeColors.teal,
              items: [
                for (final tc in OnlineTimeControl.values)
                  SplodeSegmentItem(
                    value: tc,
                    label: tc.label,
                    subtitle: tc.tag,
                  ),
              ],
              selected: _timeControl,
              onChanged: (v) => setState(() => _timeControl = v),
            ),
            const SizedBox(height: 20),
            AuthButton(
              text: _sending ? 'Sending...' : 'Send Casual Duel',
              icon: const Icon(Icons.bolt_rounded),
              style: AuthButtonStyle.primary,
              onPressed: _sending ? () {} : _send,
            ),
          ],
        ),
      ),
    );
  }
}
