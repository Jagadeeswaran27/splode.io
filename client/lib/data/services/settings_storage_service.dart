import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/domain/models/app_settings.dart';

final settingsStorageServiceProvider = Provider<SettingsStorageService>(
  (_) => SettingsStorageService(),
);

/// Local persistence for [AppSettings] backed by [SharedPreferences].
class SettingsStorageService {
  static const _isMutedKey = 'splode_settings_is_muted';
  static const _volumeKey = 'splode_settings_volume';
  static const _hapticsEnabledKey = 'splode_settings_haptics_enabled';
  static const _emotesEnabledKey = 'splode_settings_emotes_enabled';
  static const _chainSpeedKey = 'splode_settings_chain_speed';

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      isMuted: prefs.getBool(_isMutedKey) ?? false,
      volume: (prefs.getDouble(_volumeKey) ?? 1.0).clamp(0.0, 1.0),
      hapticsEnabled: prefs.getBool(_hapticsEnabledKey) ?? true,
      emotesEnabled: prefs.getBool(_emotesEnabledKey) ?? true,
      chainSpeed: ChainAnimationSpeed.fromName(prefs.getString(_chainSpeedKey)),
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_isMutedKey, settings.isMuted),
      prefs.setDouble(_volumeKey, settings.volume),
      prefs.setBool(_hapticsEnabledKey, settings.hapticsEnabled),
      prefs.setBool(_emotesEnabledKey, settings.emotesEnabled),
      prefs.setString(_chainSpeedKey, settings.chainSpeed.name),
    ]);
  }
}
