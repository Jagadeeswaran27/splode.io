import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/data/services/settings_storage_service.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SplodeHaptics.enabled = true;
  });

  group('AppSettings', () {
    test('effectiveVolume respects master mute and clamps range', () {
      const s = AppSettings(isMuted: false, volume: 0.6);
      expect(s.effectiveVolume, 0.6);

      expect(s.copyWith(isMuted: true).effectiveVolume, 0.0);
      expect(s.copyWith(volume: 1.8).volume, 1.0);
      expect(s.copyWith(volume: -0.5).volume, 0.0);
    });

    test('scaleDuration scales fast mode without dropping below 1ms', () {
      const normal = AppSettings(chainSpeed: ChainAnimationSpeed.normal);
      const fast = AppSettings(chainSpeed: ChainAnimationSpeed.fast);

      expect(
        normal.scaleDuration(const Duration(milliseconds: 350)),
        const Duration(milliseconds: 350),
      );
      expect(
        fast.scaleDuration(const Duration(milliseconds: 350)).inMilliseconds,
        lessThan(350),
      );
      expect(
        fast.scaleDuration(const Duration(milliseconds: 1)).inMilliseconds,
        greaterThanOrEqualTo(1),
      );
    });
  });

  group('SettingsStorageService', () {
    test('saves and reloads all preferences', () async {
      final service = SettingsStorageService();
      const expected = AppSettings(
        isMuted: true,
        volume: 0.35,
        hapticsEnabled: false,
        emotesEnabled: false,
        chainSpeed: ChainAnimationSpeed.fast,
      );

      await service.saveSettings(expected);
      final loaded = await service.loadSettings();

      expect(loaded, expected);
    });
  });

  group('SettingsNotifier', () {
    test('updates state, syncs haptics, unmutes on volume raise, and persists',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(settingsProvider.notifier);

      notifier.setMuted(true);
      expect(container.read(settingsProvider).isMuted, isTrue);

      notifier.setVolume(0.45);
      expect(container.read(settingsProvider).isMuted, isFalse);
      expect(container.read(settingsProvider).volume, 0.45);

      notifier.setHapticsEnabled(false);
      expect(SplodeHaptics.enabled, isFalse);

      notifier.setEmotesEnabled(false);
      expect(container.read(settingsProvider).emotesEnabled, isFalse);

      notifier.setChainSpeed(ChainAnimationSpeed.fast);
      expect(
        container.read(settingsProvider).chainSpeed,
        ChainAnimationSpeed.fast,
      );

      await notifier.flushPersistence();
      final persisted = await SettingsStorageService().loadSettings();
      expect(persisted, container.read(settingsProvider));
    });
  });
}
