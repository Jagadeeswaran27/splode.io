import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/settings_storage_service.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Preloaded settings injected from `main.dart` so launch has zero flicker.
final initialSettingsProvider = Provider<AppSettings>(
  (_) => const AppSettings(),
);

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// Manages persisted [AppSettings] and keeps [SplodeHaptics] in sync.
class SettingsNotifier extends Notifier<AppSettings> {
  Future<void> _saveQueue = Future<void>.value();

  /// Completes once all queued persistence writes have finished.
  Future<void> flushPersistence() => _saveQueue;

  @override
  AppSettings build() {
    final initial = ref.read(initialSettingsProvider);
    SplodeHaptics.enabled = initial.hapticsEnabled;
    return initial;
  }

  void setMuted(bool muted) {
    _update(state.copyWith(isMuted: muted));
  }

  void toggleMute() => setMuted(!state.isMuted);

  void setVolume(double volume) {
    final clamped = volume.clamp(0.0, 1.0);
    _update(
      state.copyWith(
        volume: clamped,
        isMuted: clamped > 0 && state.isMuted ? false : state.isMuted,
      ),
    );
  }

  void setHapticsEnabled(bool enabled) {
    SplodeHaptics.enabled = enabled;
    _update(state.copyWith(hapticsEnabled: enabled));
  }

  void setEmotesEnabled(bool enabled) {
    _update(state.copyWith(emotesEnabled: enabled));
  }

  void setChainSpeed(ChainAnimationSpeed speed) {
    _update(state.copyWith(chainSpeed: speed));
  }

  void _update(AppSettings next) {
    if (next == state) return;
    state = next;
    _saveQueue = _saveQueue.then((_) => _persist(next));
  }

  Future<void> _persist(AppSettings settings) async {
    try {
      await ref.read(settingsStorageServiceProvider).saveSettings(settings);
    } catch (e) {
      AppLogger.warn('SettingsNotifier', 'Failed to persist settings', error: e);
    }
  }
}
