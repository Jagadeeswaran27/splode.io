import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/utils/app_logger.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

/// Derived mute flag synced with persisted [settingsProvider].
final audioMutedProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s.isMuted)),
);

final audioProvider = Provider<AudioController>((ref) {
  final controller = AudioController(
    initialSettings: ref.read(settingsProvider),
    onMuteChanged: (muted) => ref.read(settingsProvider.notifier).setMuted(muted),
  );
  ref.listen<AppSettings>(
    settingsProvider,
    (_, next) => controller.applySettings(next),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

class AudioController with WidgetsBindingObserver {
  static const double _baseBgmVolume = 0.5;
  static const double _baseSearchVolume = 0.6;
  static const double _baseSfxVolume = 0.8;

  final AudioPlayer _bgmPlayer = AudioPlayer();
  final AudioPlayer _searchPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final ValueChanged<bool>? onMuteChanged;

  bool _isPlaying = false;
  bool _isSearchPlaying = false;
  bool _isDisposed = false;
  AppSettings _settings;

  int _bgmToken = 0;
  int _searchToken = 0;

  bool get isMuted => _settings.isMuted;

  double get _bgmVolume => _baseBgmVolume * _settings.effectiveVolume;
  double get _searchVolume => _baseSearchVolume * _settings.effectiveVolume;
  double get _sfxVolume => _baseSfxVolume * _settings.effectiveVolume;

  AudioController({
    AppSettings initialSettings = const AppSettings(),
    this.onMuteChanged,
  }) : _settings = initialSettings {
    _bgmPlayer.setReleaseMode(ReleaseMode.loop);
    _searchPlayer.setReleaseMode(ReleaseMode.loop);
    _sfxPlayer.setReleaseMode(ReleaseMode.stop);
    WidgetsBinding.instance.addObserver(this);
  }

  void applySettings(AppSettings next) {
    _settings = next;
    _bgmPlayer.setVolume(_bgmVolume);
    _searchPlayer.setVolume(_searchVolume);
    _sfxPlayer.setVolume(_sfxVolume);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_isPlaying) _bgmPlayer.pause();
      if (_isSearchPlaying) _searchPlayer.pause();
    } else if (state == AppLifecycleState.resumed) {
      if (_isPlaying) _bgmPlayer.resume();
      if (_isSearchPlaying) _searchPlayer.resume();
    }
  }

  void toggleMute() {
    final nextMuted = !_settings.isMuted;
    applySettings(_settings.copyWith(isMuted: nextMuted));
    onMuteChanged?.call(nextMuted);
  }

  Future<void> playMenuMusic() async {
    if (_isPlaying || _isDisposed) return;

    _isPlaying = true;
    final token = ++_bgmToken;
    await stopSearchMusic();
    if (_isDisposed || !_isPlaying || token != _bgmToken) return;

    try {
      await _bgmPlayer.play(
        AssetSource('audio/splode_theme.mp3'),
        volume: _bgmVolume,
        position: Duration.zero,
      );
      if (_isDisposed || !_isPlaying || token != _bgmToken) {
        await _bgmPlayer.stop();
      }
    } catch (e) {
      if (token == _bgmToken) _isPlaying = false;
      AppLogger.warn('AudioController', 'Failed to play menu BGM', error: e);
    }
  }

  /// Stops the Splode menu theme and loops the matchmaking search music.
  Future<void> playSearchMusic() async {
    if (_isSearchPlaying || _isDisposed) return;

    _isSearchPlaying = true;
    final token = ++_searchToken;
    await stopMusic();
    if (_isDisposed || !_isSearchPlaying || token != _searchToken) return;

    try {
      await _searchPlayer.stop();
      if (_isDisposed || !_isSearchPlaying || token != _searchToken) return;

      await _searchPlayer.play(
        AssetSource('audio/players-search.mp3'),
        volume: _searchVolume,
        position: Duration.zero,
      );
      if (_isDisposed || !_isSearchPlaying || token != _searchToken) {
        await _searchPlayer.stop();
      }
    } catch (e) {
      if (token == _searchToken) _isSearchPlaying = false;
      AppLogger.warn('AudioController', 'Failed to play search music', error: e);
    }
  }

  Future<void> stopSearchMusic() async {
    if (_isDisposed) return;

    _searchToken++;
    _isSearchPlaying = false;
    try {
      await _searchPlayer.stop();
    } catch (e) {
      AppLogger.warn('AudioController', 'Failed to stop search music', error: e);
    }
  }

  Future<void> pauseMusic() async {
    if (_isDisposed) return;

    _bgmToken++;
    if (!_isPlaying) return;
    _isPlaying = false;
    try {
      await _bgmPlayer.pause();
    } catch (e) {
      AppLogger.warn('AudioController', 'Failed to pause BGM', error: e);
    }
  }

  /// Stops menu/search music and plays the one-shot match-found cue.
  Future<void> playMatchFoundSfx() async {
    if (_isDisposed) return;

    await stopSearchMusic();
    await pauseMusic();
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.play(
        AssetSource('audio/match-making.mp3'),
        volume: _sfxVolume,
        position: Duration.zero,
      );
    } catch (e) {
      AppLogger.warn(
        'AudioController',
        'Failed to play match-making SFX',
        error: e,
      );
    }
  }

  Future<void> stopMusic() async {
    if (_isDisposed) return;

    _bgmToken++;
    _isPlaying = false;
    try {
      await _bgmPlayer.stop();
    } catch (e) {
      AppLogger.warn('AudioController', 'Failed to stop BGM', error: e);
    }
  }

  Future<void> resumeMenuMusic() async {
    if (_isPlaying || _isDisposed) return;

    _isPlaying = true;
    final token = ++_bgmToken;
    await stopSearchMusic();
    if (_isDisposed || !_isPlaying || token != _bgmToken) return;

    try {
      await _bgmPlayer.resume();
    } catch (e) {
      AppLogger.warn(
        'AudioController',
        'Failed to resume BGM; restarting menu music',
        error: e,
      );
      if (token == _bgmToken) {
        _isPlaying = false;
        await playMenuMusic();
      }
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _bgmToken++;
    _searchToken++;
    WidgetsBinding.instance.removeObserver(this);
    _bgmPlayer.dispose();
    _searchPlayer.dispose();
    _sfxPlayer.dispose();
  }
}
