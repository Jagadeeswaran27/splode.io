import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Shared dark-royal dialog chrome used across confirmations and info modals.
class SplodeDialog extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Color? iconColor;
  final Widget content;
  final List<Widget> actions;
  final Color? borderColor;
  final Color? backgroundColor;

  const SplodeDialog({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    required this.content,
    required this.actions,
    this.borderColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: backgroundColor ?? SplodeColors.dialogBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: borderColor ?? Colors.white.withValues(alpha: 0.1),
          width: 1,
        ),
      ),
      title: icon != null
          ? Row(
              children: [
                Icon(icon, color: iconColor ?? SplodeColors.gold, size: 22),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    title,
                    style: SplodeTextStyles.outfit(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            )
          : Text(
              title,
              style: SplodeTextStyles.outfit(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.25,
                letterSpacing: 0.2,
              ),
            ),
      content: content,
      actions: actions,
    );
  }
}

/// Shows a standard two-button confirmation modal using [SplodeDialog].
Future<bool> showSplodeConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'CANCEL',
  IconData? icon,
  Color? iconColor,
  Color confirmColor = SplodeColors.danger,
  Color? messageColor,
  Color? borderColor,
  bool boldMessage = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => SplodeDialog(
      title: title,
      icon: icon,
      iconColor: iconColor,
      borderColor: borderColor,
      content: Text(
        message,
        style: SplodeTextStyles.inter(
          color: messageColor ?? Colors.white70,
          fontWeight: boldMessage ? FontWeight.w600 : FontWeight.normal,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(
            cancelLabel,
            style: SplodeTextStyles.outfit(
              color: Colors.white60,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            confirmLabel,
            style: SplodeTextStyles.outfit(
              color: confirmColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
