import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.loadedPath,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.errorMessage,
  });

  final String? loadedPath;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final double speed;
  final String? errorMessage;

  PlaybackSnapshot copyWith({
    String? loadedPath,
    bool? isPlaying,
    Duration? position,
    Duration? duration,
    double? speed,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlaybackSnapshot(
      loadedPath: loadedPath ?? this.loadedPath,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      speed: speed ?? this.speed,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Riverpod controller wrapping `media_kit` [Player] with safe fallback when
/// running in headless widget/unit tests where native libmpv is not initialized.
class AudioPlaybackNotifier extends Notifier<PlaybackSnapshot> {
  Player? _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  Duration? _segmentEndStop;

  @override
  PlaybackSnapshot build() {
    ref.onDispose(_disposeResources);
    return const PlaybackSnapshot();
  }

  Player? _ensurePlayer() {
    if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
    if (_player != null) return _player;
    try {
      final p = Player();
      _subs.add(
        p.stream.playing.listen((playing) {
          state = state.copyWith(isPlaying: playing);
        }),
      );
      _subs.add(
        p.stream.position.listen((pos) {
          state = state.copyWith(position: pos);
          final endStop = _segmentEndStop;
          if (endStop != null && pos >= endStop && state.isPlaying) {
            _segmentEndStop = null;
            unawaited(pause());
          }
        }),
      );
      _subs.add(
        p.stream.duration.listen((dur) {
          if (dur > Duration.zero) {
            state = state.copyWith(duration: dur);
          }
        }),
      );
      _player = p;
      return _player;
    } catch (_) {
      return null;
    }
  }

  Future<void> openFile(String filePath, {Duration? knownDuration}) async {
    _segmentEndStop = null;
    state = state.copyWith(
      loadedPath: filePath,
      position: Duration.zero,
      duration: knownDuration ?? state.duration,
      isPlaying: false,
      clearError: true,
    );

    if (!await File(filePath).exists()) {
      state = state.copyWith(
        errorMessage: 'Audio file not found on disk: $filePath',
      );
      return;
    }

    final player = _ensurePlayer();
    if (player == null) return;
    try {
      await player.open(Media(Uri.file(filePath).toString()), play: false);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Audio playback error: $e');
    }
  }

  Future<void> play() async {
    final player = _ensurePlayer();
    if (player == null) {
      state = state.copyWith(isPlaying: true);
      return;
    }
    await player.play();
  }

  Future<void> pause() async {
    _segmentEndStop = null;
    final player = _player;
    if (player == null) {
      state = state.copyWith(isPlaying: false);
      return;
    }
    await player.pause();
  }

  Future<void> togglePlayPause() async {
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    _segmentEndStop = null;
    state = state.copyWith(position: position);
    final player = _player;
    if (player != null) {
      await player.seek(position);
    }
  }

  Future<void> playSegment(Duration start, Duration end) async {
    await seek(start);
    _segmentEndStop = end;
    await play();
  }

  Future<void> setSpeed(double rate) async {
    final clamped = rate.clamp(0.25, 4.0);
    state = state.copyWith(speed: clamped);
    final player = _player;
    if (player != null) {
      await player.setRate(clamped);
    }
  }

  void _disposeResources() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    final p = _player;
    _player = null;
    if (p != null) {
      unawaited(p.dispose());
    }
  }
}

final audioPlaybackProvider =
    NotifierProvider<AudioPlaybackNotifier, PlaybackSnapshot>(
  AudioPlaybackNotifier.new,
);
