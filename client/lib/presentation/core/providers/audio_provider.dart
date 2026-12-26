import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/utils/app_logger.dart';

/// Tracks whether app audio is muted without relying on legacy ChangeNotifierProvider.
class AudioMutedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool muted) => state = muted;
}

final audioMutedProvider = NotifierProvider<AudioMutedNotifier, bool>(
  AudioMutedNotifier.new,
);

final audioProvider = Provider<AudioController>((ref) {
  final controller = AudioController(
    onMuteChanged: (muted) => ref.read(audioMutedProvider.notifier).set(muted),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

class AudioController with WidgetsBindingObserver {
  final AudioPlayer _bgmPlayer = AudioPlayer();
  final AudioPlayer _searchPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final ValueChanged<bool>? onMuteChanged;

  bool _isPlaying = false;
  bool _isSearchPlaying = false;
  bool _isDisposed = false;
  bool _isMuted = false;

  int _bgmToken = 0;
  int _searchToken = 0;

  bool get isMuted => _isMuted;

  AudioController({this.onMuteChanged}) {
    _bgmPlayer.setReleaseMode(ReleaseMode.loop);
    _searchPlayer.setReleaseMode(ReleaseMode.loop);
    _sfxPlayer.setReleaseMode(ReleaseMode.stop);
    WidgetsBinding.instance.addObserver(this);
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
    _isMuted = !_isMuted;
    _bgmPlayer.setVolume(_isMuted ? 0.0 : 0.5);
    _searchPlayer.setVolume(_isMuted ? 0.0 : 0.6);
    _sfxPlayer.setVolume(_isMuted ? 0.0 : 0.8);
    onMuteChanged?.call(_isMuted);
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
        volume: _isMuted ? 0.0 : 0.5,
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
        volume: _isMuted ? 0.0 : 0.6,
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
        volume: _isMuted ? 0.0 : 0.8,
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
