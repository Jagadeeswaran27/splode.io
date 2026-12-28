import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Frosted-glass selectable mode card for the Online Multiplayer hub.
///
/// Designed to match the royal constellation aesthetic and remain reusable as
/// additional online modes (rooms, tournaments, etc.) are added.
class OnlineModeCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final String? badgeLabel;
  final bool isEnabled;
  final VoidCallback onTap;

  const OnlineModeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accentColor = SplodeColors.gold,
    this.badgeLabel,
    this.isEnabled = true,
  });

  @override
  State<OnlineModeCard> createState() => _OnlineModeCardState();
}

class _OnlineModeCardState extends State<OnlineModeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.isEnabled;
    final accent = widget.accentColor;

    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) =>
          Transform.scale(scale: _scaleAnimation.value, child: child),
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) => _pressController.reverse(),
        onTapCancel: () => _pressController.reverse(),
        onTap: () {
          SplodeHaptics.lightImpact();
          widget.onTap();
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
              if (enabled)
                BoxShadow(
                  color: accent.withValues(alpha: 0.08),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: enabled
                        ? [
                            const Color(0xFF1B1A17).withValues(alpha: 0.56),
                            const Color(0xFF131312).withValues(alpha: 0.44),
                          ]
                        : [
                            const Color(0xFF181715).withValues(alpha: 0.40),
                            const Color(0xFF111110).withValues(alpha: 0.34),
                          ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: enabled
                        ? accent.withValues(alpha: 0.38)
                        : Colors.white.withValues(alpha: 0.08),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: enabled
                            ? accent.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.04),
                        border: Border.all(
                          color: enabled
                              ? accent.withValues(alpha: 0.50)
                              : Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: Icon(
                        widget.icon,
                        color: enabled ? accent : Colors.white38,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SplodeTextStyles.outfit(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: enabled
                                        ? Colors.white
                                        : Colors.white60,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              if (widget.badgeLabel != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: enabled
                                        ? accent.withValues(alpha: 0.18)
                                        : Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: enabled
                                          ? accent.withValues(alpha: 0.40)
                                          : Colors.white.withValues(
                                              alpha: 0.10,
                                            ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    widget.badgeLabel!,
                                    style: SplodeTextStyles.outfit(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: enabled
                                          ? SplodeColors.goldHighlight
                                          : Colors.white38,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SplodeTextStyles.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                              color: enabled ? Colors.white60 : Colors.white38,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      enabled
                          ? Icons.chevron_right_rounded
                          : Icons.schedule_rounded,
                      color: enabled ? accent.withValues(alpha: 0.85) : Colors.white24,
                      size: enabled ? 24 : 19,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
