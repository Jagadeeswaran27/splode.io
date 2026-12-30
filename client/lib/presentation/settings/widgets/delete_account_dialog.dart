import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Displays a confirmation dialog for permanent account deletion.
///
/// Guest accounts use a single confirmation step; Google-linked accounts
/// require typing `DELETE` before the destructive action unlocks.
Future<bool> showDeleteAccountDialog(
  BuildContext context, {
  required bool isGuest,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _DeleteAccountDialog(isGuest: isGuest),
  );
  return result ?? false;
}

/// Displays a non-dismissible blocking overlay while account deletion runs.
///
/// Returns the pushed [DialogRoute] so callers can safely remove that exact
/// route via `if (route.isActive) navigator.removeRoute(route)`.
DialogRoute<void> pushDeletingAccountOverlay(NavigatorState navigator) {
  final route = DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 36),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
            decoration: BoxDecoration(
              color: SplodeColors.dialogBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: SplodeColors.danger.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: SplodeColors.danger,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Deleting Account…',
                  textAlign: TextAlign.center,
                  style: SplodeTextStyles.outfit(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Please wait while we remove your data.',
                  textAlign: TextAlign.center,
                  style: SplodeTextStyles.inter(
                    color: Colors.white60,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  navigator.push(route);
  return route;
}

class _DeleteAccountDialog extends StatefulWidget {
  final bool isGuest;

  const _DeleteAccountDialog({required this.isGuest});

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();
  bool _matchesDelete = false;

  @override
  void initState() {
    super.initState();
    _matchesDelete = widget.isGuest;
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final matches = _controller.text.trim() == 'DELETE';
    if (matches != _matchesDelete) {
      setState(() => _matchesDelete = matches);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isGuest ? 'Delete Guest Account?' : 'Delete Account?';

    return AlertDialog(
      backgroundColor: SplodeColors.dialogBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: SplodeColors.danger.withValues(alpha: 0.35)),
      ),
      title: Row(
        children: [
          const Icon(
            Icons.delete_forever_rounded,
            color: SplodeColors.danger,
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: SplodeTextStyles.outfit(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'This permanently deletes your profile, stats, bot history, friends, and push tokens. This cannot be undone.',
            style: SplodeTextStyles.inter(
              color: Colors.white70,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Past online matches remain visible to opponents as "Deleted Player".',
            style: SplodeTextStyles.inter(
              color: Colors.white54,
              fontSize: 12,
              height: 1.35,
            ),
          ),
          if (!widget.isGuest) ...[
            const SizedBox(height: 16),
            Text(
              'Type DELETE to confirm',
              style: SplodeTextStyles.outfit(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: false,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              style: SplodeTextStyles.outfit(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
              decoration: InputDecoration(
                hintText: 'DELETE',
                hintStyle: SplodeTextStyles.outfit(
                  color: Colors.white24,
                  fontSize: 14,
                  letterSpacing: 1.6,
                ),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.04),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: SplodeColors.danger.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'CANCEL',
            style: SplodeTextStyles.outfit(
              color: Colors.white60,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
        ),
        TextButton(
          onPressed: _matchesDelete
              ? () => Navigator.of(context).pop(true)
              : null,
          child: Text(
            'DELETE ACCOUNT',
            style: SplodeTextStyles.outfit(
              color: _matchesDelete
                  ? SplodeColors.danger
                  : SplodeColors.danger.withValues(alpha: 0.35),
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
        ),
      ],
    );
  }
}
