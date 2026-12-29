import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';

/// Shared obsidian glass section wrapper used across [SettingsScreen].
class SettingsSectionCard extends StatelessWidget {
  final String title;
  final String? badgeLabel;
  final Color? accentColor;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const SettingsSectionCard({
    super.key,
    required this.title,
    this.badgeLabel,
    this.accentColor,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  @override
  Widget build(BuildContext context) {
    final borderAccent = accentColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 4, bottom: 10),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(alpha: 0.45),
                    letterSpacing: 2.2,
                  ),
                ),
              ),
              if (badgeLabel != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (borderAccent ?? SplodeColors.gold).withValues(
                      alpha: 0.12,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (borderAccent ?? SplodeColors.gold).withValues(
                        alpha: 0.34,
                      ),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    badgeLabel!,
                    style: SplodeTextStyles.outfit(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: borderAccent ?? SplodeColors.goldLight,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: borderAccent != null
                  ? borderAccent.withValues(alpha: 0.28)
                  : Colors.white.withValues(alpha: 0.09),
              width: 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: borderAccent != null
                  ? [
                      borderAccent.withValues(alpha: 0.08),
                      Colors.white.withValues(alpha: 0.02),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.045),
                      Colors.white.withValues(alpha: 0.018),
                    ],
            ),
          ),
          child: child,
        ),
      ],
    );
  }
}

/// Hairline horizontal separator inside a [SettingsSectionCard].
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.8,
      color: Colors.white.withValues(alpha: 0.06),
    );
  }
}

/// Consistent icon + title + subtitle + trailing control row for settings.
class SettingsRow extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color accentColor;
  final bool enabled;
  final Color? titleColor;

  const SettingsRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.accentColor = SplodeColors.gold,
    this.enabled = true,
    this.titleColor,
  }) : assert(icon != null || leading != null);

  @override
  Widget build(BuildContext context) {
    final rowContent = AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1.0 : 0.50,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.28),
                  width: 0.9,
                ),
              ),
              alignment: Alignment.center,
              child: leading ?? Icon(icon!, size: 19, color: accentColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SplodeTextStyles.outfit(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor ?? Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SplodeTextStyles.inter(
                        fontSize: 12,
                        color: Colors.white54,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ],
          ],
        ),
      ),
    );

    if (onTap == null || !enabled) return rowContent;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      splashColor: accentColor.withValues(alpha: 0.12),
      highlightColor: accentColor.withValues(alpha: 0.06),
      child: rowContent,
    );
  }
}
