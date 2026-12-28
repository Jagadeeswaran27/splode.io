import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Signature Splode toggle using a glowing orb gliding inside a recessed track.
class SplodeOrbToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final bool enabled;

  const SplodeOrbToggle({
    super.key,
    required this.value,
    this.onChanged,
    this.activeColor = SplodeColors.gold,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final isInteractive = enabled && onChanged != null;
    final isOn = value && enabled;
    final trackColor = isOn
        ? activeColor.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: enabled ? 0.05 : 0.03);
    final borderColor = isOn
        ? activeColor.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: enabled ? 0.14 : 0.07);
    final orbColor = isOn
        ? activeColor
        : Colors.white.withValues(alpha: enabled ? 0.34 : 0.18);

    return Semantics(
      toggled: value,
      enabled: isInteractive,
      button: isInteractive,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isInteractive
            ? () {
                SplodeHaptics.selectionClick();
                onChanged!(!value);
              }
            : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: enabled ? 1.0 : 0.55,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 50,
            height: 28,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.35),
                    radius: 0.9,
                    colors: isOn
                        ? [Colors.white.withValues(alpha: 0.92), orbColor]
                        : [
                            Colors.white.withValues(alpha: enabled ? 0.5 : 0.25),
                            orbColor,
                          ],
                  ),
                  boxShadow: isOn
                      ? [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.60),
                            blurRadius: 10,
                            spreadRadius: 0.5,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
