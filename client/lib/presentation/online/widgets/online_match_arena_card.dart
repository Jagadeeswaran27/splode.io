import 'dart:math' as math;
import 'dart:ui';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/widgets/online_arena_slots.dart';
import 'package:client/presentation/online/widgets/online_countdown_ring.dart';

/// Single persistent frosted-glass card that morphs smoothly in-place from
/// **Searching** (orbital radar + elapsed timer + Cancel) into **Match Found**
/// (dual-color spotlights, layered orbs, opponent reveal, and 5s countdown).
class OnlineMatchArenaCard extends StatefulWidget {
  final bool isMatched;
  final String username;
  final int blastPoints;
  final OnlineMode mode;
  final OnlineGridOption grid;
  final OnlineTimeControl timeControl;
  final int elapsedSeconds;
  final VoidCallback onCancel;
  final OnlineMatchSnapshot? snapshot;
  final String? myUserId;
  final Duration revealDuration;

  const OnlineMatchArenaCard({
    super.key,
    required this.isMatched,
    required this.username,
    required this.blastPoints,
    required this.mode,
    required this.grid,
    required this.timeControl,
    required this.elapsedSeconds,
    required this.onCancel,
    this.snapshot,
    this.myUserId,
    this.revealDuration = const Duration(seconds: 5),
  });

  @override
  State<OnlineMatchArenaCard> createState() => _OnlineMatchArenaCardState();
}

class _OnlineMatchArenaCardState extends State<OnlineMatchArenaCard>
    with TickerProviderStateMixin {
  late final AnimationController _pulse;
  late final AnimationController _orbit;
  late final AnimationController _reveal;
  late final AnimationController _countdown;

  late final Animation<double> _shockwave;
  late final Animation<double> _nameWipe;
  late final Animation<double> _bpRoll;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _orbit = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _countdown = AnimationController(
      vsync: this,
      duration: widget.revealDuration,
    );

    _shockwave = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutQuart),
    );
    _nameWipe = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.22, 0.78, curve: Curves.easeOutCubic),
    );
    _bpRoll = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
    );

    if (widget.isMatched) {
      _reveal.forward();
      _countdown.forward();
    }
  }

  @override
  void didUpdateWidget(OnlineMatchArenaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isMatched && !oldWidget.isMatched) {
      _reveal.forward(from: 0);
      _countdown
        ..duration = widget.revealDuration
        ..forward(from: 0);
    } else if (!widget.isMatched && oldWidget.isMatched) {
      _reveal.reset();
      _countdown.reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _orbit.dispose();
    _reveal.dispose();
    _countdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot;
    final matched = widget.isMatched && snap != null;
    final accent = (matched ? snap.mode == 'ranked' : widget.mode == OnlineMode.ranked)
        ? const Color(0xFFD4A44C)
        : const Color(0xFF14B8A6);

    final myPlayer = matched
        ? snap.players.firstWhere(
            (p) => p.userId == widget.myUserId,
            orElse: () => snap.players.first,
          )
        : null;
    final opponent = matched
        ? snap.players.firstWhere(
            (p) => p.userId != myPlayer!.userId,
            orElse: () => snap.players.last,
          )
        : null;

    final poolLabel = matched
        ? '${snap.mode.toUpperCase()} · ${snap.state.rows}×${snap.state.cols} · ${snap.turnSeconds}s'
        : '${widget.mode.label} · ${widget.grid.label} · ${widget.timeControl.label}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.44),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: accent.withValues(alpha: matched ? 0.16 : 0.09),
                blurRadius: matched ? 30 : 24,
                spreadRadius: matched ? 1.5 : 0.5,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 420),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF211F1A).withValues(alpha: 0.64),
                      const Color(0xFF141312).withValues(alpha: 0.54),
                      const Color(0xFF0E0E0D).withValues(alpha: 0.62),
                    ],
                    stops: const [0.0, 0.48, 1.0],
                  ),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: accent.withValues(alpha: matched ? 0.42 : 0.28),
                    width: matched ? 1.2 : 1.0,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Dual-color ambient spotlights span edge-to-edge under the border.
                    Positioned(
                      left: -12,
                      top: 18,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 520),
                          opacity: matched ? 1.0 : 0.0,
                          child: ArenaSpotlightGlow(
                            color: myPlayer?.color ?? accent,
                            opacity: 0.13,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -12,
                      top: 18,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 520),
                          opacity: matched ? 1.0 : 0.0,
                          child: ArenaSpotlightGlow(
                            color: opponent?.color ?? accent,
                            opacity: 0.13,
                          ),
                        ),
                      ),
                    ),
                    // Top metallic sheen hairline flush with the card edge.
                    Positioned(
                      top: 0,
                      left: 24,
                      right: 24,
                      child: IgnorePointer(
                        child: Container(
                          height: 1,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                accent.withValues(alpha: matched ? 0.68 : 0.40),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Shockwave ring bursts out from behind VS when matched.
                    Positioned(
                      top: 68,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _shockwave,
                          builder: (context, _) {
                            final p = _shockwave.value;
                            if (!matched || p <= 0 || p >= 1) {
                              return const SizedBox.shrink();
                            }
                            final size = 44.0 + (p * 230.0);
                            return Container(
                              width: size,
                              height: size,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: accent.withValues(
                                    alpha: (1.0 - p) * 0.50,
                                  ),
                                  width: 2.0 * (1.0 - p) + 0.4,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                        // Flanked header morphs smoothly from FINDING MATCH to MATCH FOUND.
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 340),
                          switchInCurve: Curves.easeOutCubic,
                          child: Row(
                            key: ValueKey(matched ? 'hdr_found' : 'hdr_search'),
                            children: [
                              Expanded(
                                child: ArenaFadeLine(
                                  color: accent,
                                  rightToLeft: true,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  matched ? 'MATCH FOUND' : 'FINDING MATCH',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 2.6,
                                    color: matched
                                        ? const Color(0xFFFFDF7D)
                                        : Colors.white54,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: ArenaFadeLine(
                                  color: accent,
                                  rightToLeft: false,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        // Persistent matchup row: left stays anchored, right morphs radar -> orb.
                        AnimatedBuilder(
                          animation: Listenable.merge([_pulse, _reveal]),
                          builder: (context, _) {
                            final wave = 0.5 +
                                0.5 * math.sin(_pulse.value * math.pi * 2);
                            final myColor = myPlayer?.color ?? accent;
                            final myName = myPlayer?.username ?? widget.username;
                            final myRating =
                                myPlayer?.rating ?? widget.blastPoints;

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildPlayerColumn(
                                    avatar: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 380),
                                      transitionBuilder: (child, anim) =>
                                          FadeTransition(
                                            opacity: anim,
                                            child: ScaleTransition(
                                              scale: Tween<double>(
                                                begin: 0.86,
                                                end: 1.0,
                                              ).animate(anim),
                                              child: child,
                                            ),
                                          ),
                                      child: ArenaOrbAvatar(
                                        key: ValueKey(
                                          matched ? 'my_orb' : 'my_icon',
                                        ),
                                        color: myColor,
                                        pulse: wave,
                                        showPersonIcon: !matched,
                                      ),
                                    ),
                                    role: matched ? 'YOU' : null,
                                    name: myName,
                                    bpText: '$myRating BP',
                                    accent: myColor,
                                    isFirst: matched && myPlayer?.seatIndex == 0,
                                    matched: matched,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: ArenaVsCrest(
                                    accent: accent,
                                    pulse: wave,
                                    isMatched: matched,
                                  ),
                                ),
                                Expanded(
                                  child: _buildRightColumn(
                                    matched: matched,
                                    opponent: opponent,
                                    accent: accent,
                                    wave: wave,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                        Container(
                          height: 1,
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                accent.withValues(alpha: matched ? 0.30 : 0.14),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Persistent pool metadata chip.
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.045),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            poolLabel,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white60,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Lower deck morphs in-place between elapsed pill and 5s countdown ring.
                        AnimatedSize(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            switchInCurve: Curves.easeOutBack,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.88,
                                  end: 1.0,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: matched
                                ? Column(
                                    key: const ValueKey('deck_countdown'),
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      OnlineCountdownRing(
                                        controller: _countdown,
                                        totalDuration: widget.revealDuration,
                                        accentColor: accent,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'ENTERING ARENA',
                                        style: GoogleFonts.outfit(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white38,
                                          letterSpacing: 2.4,
                                        ),
                                      ),
                                    ],
                                  )
                                : AnimatedBuilder(
                                    key: const ValueKey('deck_elapsed'),
                                    animation: _pulse,
                                    builder: (context, _) {
                                      final glow = 0.12 +
                                          0.12 *
                                              math.sin(
                                                _pulse.value * math.pi * 2,
                                              );
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(
                                            alpha: glow * 0.5,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: accent.withValues(
                                              alpha: 0.25 + glow,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          formatElapsed(widget.elapsedSeconds),
                                          style: GoogleFonts.outfit(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: 1.6,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Cancel button collapses cleanly when matched.
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: matched
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: AuthButton(
                    text: 'Cancel',
                    icon: const Icon(Icons.close_rounded),
                    style: AuthButtonStyle.outline,
                    onPressed: widget.onCancel,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRightColumn({
    required bool matched,
    required OnlinePlayer? opponent,
    required Color accent,
    required double wave,
  }) {
    final avatar = AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.65, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: matched && opponent != null
          ? ArenaOrbAvatar(
              key: const ValueKey('opp_orb'),
              color: opponent.color,
              pulse: wave,
            )
          : ArenaRadarAvatar(
              key: const ValueKey('opp_radar'),
              pulseController: _pulse,
              orbitController: _orbit,
              color: accent,
            ),
    );

    if (!matched || opponent == null) {
      return _buildPlayerColumn(
        avatar: avatar,
        role: null,
        name: 'Searching…',
        bpText: searchWindowLabel(widget.elapsedSeconds),
        accent: Colors.white54,
        isFirst: false,
        matched: false,
      );
    }

    final startBp = (opponent.rating - 80).clamp(0, opponent.rating);
    final shownBp =
        (startBp + ((opponent.rating - startBp) * _bpRoll.value)).round();

    return _buildPlayerColumn(
      avatar: avatar,
      role: 'OPPONENT',
      name: opponent.username,
      bpText: '$shownBp BP',
      accent: opponent.color,
      isFirst: opponent.seatIndex == 0,
      matched: true,
      nameProgress: _nameWipe.value,
    );
  }

  Widget _buildPlayerColumn({
    required Widget avatar,
    required String? role,
    required String name,
    required String bpText,
    required Color accent,
    required bool isFirst,
    required bool matched,
    double nameProgress = 1.0,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        const SizedBox(height: 10),
        ClipRect(
          child: Opacity(
            opacity: matched ? nameProgress.clamp(0.0, 1.0) : 1.0,
            child: Transform.translate(
              offset: Offset(0, matched ? (1.0 - nameProgress) * 16.0 : 0.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (role != null) ...[
                    Text(
                      role,
                      style: GoogleFonts.outfit(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.0,
                        color: Colors.white38,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      fontSize: matched ? 16 : 14,
                      fontWeight: matched ? FontWeight.w800 : FontWeight.w600,
                      color: matched ? Colors.white : Colors.white70,
                      letterSpacing: matched ? 0.2 : 0.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: matched ? 1.5 : 0,
          width: matched ? 48 * nameProgress.clamp(0.0, 1.0) : 0,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                accent.withValues(alpha: 0.85),
                Colors.transparent,
              ],
            ),
          ),
        ),
        SizedBox(height: matched ? 6 : 2),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: matched ? 9 : 0,
            vertical: matched ? 2.5 : 0,
          ),
          decoration: matched
              ? BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.30),
                    width: 0.8,
                  ),
                )
              : null,
          child: Text(
            bpText,
            style: GoogleFonts.inter(
              fontSize: matched ? 11 : 11.5,
              fontWeight: matched ? FontWeight.w700 : FontWeight.w600,
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 7),
        if (isFirst)
          ArenaFirstTag(color: accent)
        else
          const SizedBox(height: 14),
      ],
    );
  }
}
