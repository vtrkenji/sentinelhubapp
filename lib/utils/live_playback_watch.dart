import 'dart:async';

import 'package:media_kit/media_kit.dart';

import 'video_controller_config.dart';

/// Observa o primeiro quadro e, depois, se o vídeo ao vivo parou de avançar.
class LivePlaybackWatch {
  LivePlaybackWatch({
    required this.player,
    required this.onFirstFrameTimeout,
    required this.onStall,
    this.firstFrameTimeout = const Duration(seconds: 25),
    this.stallTimeout = const Duration(seconds: 8),
    this.interval = const Duration(seconds: 2),
  });

  final Player? Function() player;
  final void Function() onFirstFrameTimeout;
  final void Function() onStall;
  final Duration firstFrameTimeout;
  final Duration stallTimeout;
  final Duration interval;

  Timer? _timer;
  DateTime? _startedAt;
  DateTime? _lastAdvanceAt;
  String? _lastProgress;
  bool _seenPicture = false;
  bool _checking = false;
  bool _fired = false;

  void start() {
    cancel();
    _startedAt = DateTime.now();
    _lastAdvanceAt = _startedAt;
    _lastProgress = null;
    _seenPicture = false;
    _fired = false;
    _timer = Timer.periodic(interval, (_) {
      unawaited(_tick());
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    if (_checking || _fired) return;
    final current = player();
    if (current == null) return;

    _checking = true;
    try {
      final now = DateTime.now();
      if (!livePictureReady(current)) {
        final startedAt = _startedAt;
        if (startedAt != null && now.difference(startedAt) >= firstFrameTimeout) {
          _fired = true;
          onFirstFrameTimeout();
        }
        return;
      }

      _seenPicture = true;
      final progress = await livePlaybackProgress(current);
      if (progress == null) return;

      if (_lastProgress != progress) {
        _lastProgress = progress;
        _lastAdvanceAt = now;
        return;
      }

      final lastAdvanceAt = _lastAdvanceAt;
      if (_seenPicture &&
          lastAdvanceAt != null &&
          now.difference(lastAdvanceAt) >= stallTimeout) {
        _fired = true;
        onStall();
      }
    } finally {
      _checking = false;
    }
  }
}
