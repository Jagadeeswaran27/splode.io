import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';

/// Reusable circular avatar showing a player's Google photo when available
/// (cached in memory and on disk), with a themed icon fallback for guests,
/// missing URLs, or offline errors.
class SplodeAvatar extends StatelessWidget {
  final String? avatarUrl;
  final double radius;
  final bool isGuest;
  final Color accentColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final Color? iconColor;
  final double? iconSize;

  const SplodeAvatar({
    super.key,
    this.avatarUrl,
    this.radius = 20,
    this.isGuest = false,
    this.accentColor = SplodeColors.gold,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.iconColor,
    this.iconSize,
  });

  bool get _hasValidUrl {
    final trimmed = avatarUrl?.trim() ?? '';
    return trimmed.startsWith('https://') || trimmed.startsWith('http://');
  }

  @override
  Widget build(BuildContext context) {
    final diameter = radius * 2;
    final resolvedBg = backgroundColor ?? accentColor.withValues(alpha: 0.14);
    final resolvedBorder = borderColor ?? accentColor.withValues(alpha: 0.30);
    final fallback = Icon(
      isGuest ? Icons.person_outline_rounded : Icons.person_rounded,
      color: iconColor ?? accentColor,
      size: iconSize ?? radius,
    );

    final Widget inner;
    if (_hasValidUrl) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cachePx = (diameter * dpr).round().clamp(32, 512);
      inner = CachedNetworkImage(
        imageUrl: avatarUrl!.trim(),
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
        memCacheWidth: cachePx,
        maxWidthDiskCache: 512,
        fadeInDuration: const Duration(milliseconds: 140),
        placeholder: (_, _) => Center(child: fallback),
        errorWidget: (_, _, _) => Center(child: fallback),
      );
    } else {
      inner = Center(child: fallback);
    }

    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedBg,
        border: borderWidth > 0
            ? Border.all(color: resolvedBorder, width: borderWidth)
            : null,
      ),
      child: ClipOval(child: inner),
    );
  }
}
