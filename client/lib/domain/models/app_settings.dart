import 'package:equatable/equatable.dart';

/// Chain-reaction playback speed preference for local and online matches.
enum ChainAnimationSpeed {
  normal(label: 'Normal', multiplier: 1.0),
  fast(label: 'Fast', multiplier: 2 / 3);

  final String label;
  final double multiplier;

  const ChainAnimationSpeed({
    required this.label,
    required this.multiplier,
  });

  static ChainAnimationSpeed fromName(String? raw) {
    return ChainAnimationSpeed.values.firstWhere(
      (v) => v.name == raw,
      orElse: () => ChainAnimationSpeed.normal,
    );
  }
}

/// Persisted user preferences for Splode.io.
class AppSettings extends Equatable {
  final bool isMuted;
  final double volume;
  final bool hapticsEnabled;
  final bool emotesEnabled;
  final ChainAnimationSpeed chainSpeed;

  const AppSettings({
    this.isMuted = false,
    this.volume = 1.0,
    this.hapticsEnabled = true,
    this.emotesEnabled = true,
    this.chainSpeed = ChainAnimationSpeed.normal,
  });

  double get effectiveVolume => isMuted ? 0.0 : volume.clamp(0.0, 1.0);

  Duration scaleDuration(Duration base) {
    final scaledMs = (base.inMilliseconds * chainSpeed.multiplier).round();
    return Duration(milliseconds: scaledMs < 1 ? 1 : scaledMs);
  }

  AppSettings copyWith({
    bool? isMuted,
    double? volume,
    bool? hapticsEnabled,
    bool? emotesEnabled,
    ChainAnimationSpeed? chainSpeed,
  }) {
    return AppSettings(
      isMuted: isMuted ?? this.isMuted,
      volume: (volume ?? this.volume).clamp(0.0, 1.0),
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      emotesEnabled: emotesEnabled ?? this.emotesEnabled,
      chainSpeed: chainSpeed ?? this.chainSpeed,
    );
  }

  @override
  List<Object> get props => [
        isMuted,
        volume,
        hapticsEnabled,
        emotesEnabled,
        chainSpeed,
      ];
}
