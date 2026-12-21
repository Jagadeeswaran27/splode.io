import 'dart:ui';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';

/// Clean VS-style matchmaking search card showing the player awaiting an opponent.
class OnlineSearchingView extends StatefulWidget {
  final String username;
  final int blastPoints;
  final OnlineMode mode;
  final OnlineGridOption grid;
  final OnlineTimeControl timeControl;
  final int elapsedSeconds;
  final VoidCallback onCancel;

  const OnlineSearchingView({
    super.key,
    required this.username,
    required this.blastPoints,
    required this.mode,
    required this.grid,
    required this.timeControl,
    required this.elapsedSeconds,
    required this.onCancel,
  });

  @override
  State<OnlineSearchingView> createState() => _OnlineSearchingViewState();
}

class _OnlineSearchingViewState extends State<OnlineSearchingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.mode == OnlineMode.ranked
        ? const Color(0xFFD4A44C)
        : const Color(0xFF14B8A6);
    final windowLabel = searchWindowLabel(widget.elapsedSeconds);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF1B1A17).withValues(alpha: 0.52),
                    const Color(0xFF131312).withValues(alpha: 0.42),
                  ],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: accent.withValues(alpha: 0.28),
                  width: 1.2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Expanded(
                        child: _PlayerSlot(
                          name: widget.username,
                          subtitle: '${widget.blastPoints} BP',
                          icon: Icons.person_rounded,
                          color: accent,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'VS',
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Colors.white38,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _SearchingSlot(
                          controller: _pulseController,
                          rangeLabel: windowLabel,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    formatElapsed(widget.elapsedSeconds),
                    style: GoogleFonts.outfit(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.mode.label} · ${widget.grid.label} · ${widget.timeControl.label}',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white54,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        AuthButton(
          text: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          style: AuthButtonStyle.outline,
          onPressed: widget.onCancel,
        ),
      ],
    );
  }
}

class _PlayerSlot extends StatelessWidget {
  final String name;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _PlayerSlot({
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.14),
            border: Border.all(color: color.withValues(alpha: 0.55), width: 1.5),
          ),
          child: Icon(icon, color: color, size: 26),
        ),
        const SizedBox(height: 10),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _SearchingSlot extends StatelessWidget {
  final AnimationController controller;
  final String rangeLabel;
  final Color color;

  const _SearchingSlot({
    required this.controller,
    required this.rangeLabel,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 78,
          height: 58,
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, child) {
              final p = controller.value;
              final size = 54.0 + (p * 24.0);
              final alpha = (1.0 - p) * 0.45;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.withValues(alpha: alpha),
                        width: 1.5,
                      ),
                    ),
                  ),
                  child!,
                ],
              );
            },
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.person_search_rounded,
                color: Colors.white54,
                size: 26,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Searching…',
          style: GoogleFonts.outfit(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          rangeLabel,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.white54,
          ),
        ),
      ],
    );
  }
}
