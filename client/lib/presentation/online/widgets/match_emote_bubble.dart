import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/match_emote.dart';

/// Animated floating speech bubble displaying the sender tag above the emote.
class MatchEmoteBubble extends StatefulWidget {
  final ActiveEmoteEvent event;
  final Color accentColor;
  final bool alignLeft;
  final bool center;
  final bool embedded;
  final String? senderName;

  const MatchEmoteBubble({
    super.key,
    required this.event,
    required this.accentColor,
    required this.alignLeft,
    this.center = false,
    this.embedded = false,
    this.senderName,
  });

  @override
  State<MatchEmoteBubble> createState() => _MatchEmoteBubbleState();
}

class _MatchEmoteBubbleState extends State<MatchEmoteBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..forward();
  }

  @override
  void didUpdateWidget(MatchEmoteBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.seq != widget.event.seq) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;

          // Springy pop-in (0.0 -> 0.14), hold, smooth fade-out (0.76 -> 1.0).
          final popProgress = (t / 0.14).clamp(0.0, 1.0);
          final scale = t < 0.14
              ? Curves.easeOutBack.transform(popProgress)
              : 1.0 + (t > 0.76 ? ((t - 0.76) / 0.24) * 0.06 : 0.0);
          final opacity = t < 0.76
              ? 1.0
              : (1.0 - ((t - 0.76) / 0.24)).clamp(0.0, 1.0);

          // Gentle comedic wiggle right after popping in.
          final wiggle = t < 0.45
              ? math.sin(t * math.pi * 10) * (1.0 - (t / 0.45)) * 0.08
              : 0.0;

          // Subtle upward float.
          final dy = -t * 10.0;

          final animated = Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.rotate(
                angle: wiggle,
                child: Transform.scale(scale: scale, child: child),
              ),
            ),
          );
          if (widget.embedded) return animated;
          return Align(
            alignment: widget.center
                ? Alignment.topCenter
                : (widget.alignLeft ? Alignment.topLeft : Alignment.topRight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: animated,
            ),
          );
        },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: (widget.senderName != null && widget.senderName!.isNotEmpty)
                ? 7
                : 8,
          ),
          constraints: const BoxConstraints(maxWidth: 220),
          decoration: BoxDecoration(
            color: SplodeColors.dialogBackground.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(
              (widget.senderName != null && widget.senderName!.isNotEmpty)
                  ? 18
                  : 999,
            ),
            border: Border.all(
              color: widget.accentColor.withValues(alpha: 0.75),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.accentColor.withValues(alpha: 0.25),
                blurRadius: 16,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.senderName != null &&
                  widget.senderName!.isNotEmpty) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: widget.accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        widget.senderName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SplodeTextStyles.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
              ],
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.event.emote.emoji,
                    style: const TextStyle(fontSize: 20),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      widget.event.emote.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SplodeTextStyles.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
