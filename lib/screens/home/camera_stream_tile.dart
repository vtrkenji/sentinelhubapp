import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../config/app_config.dart';
import '../../models/camera.dart';
import '../../utils/live_playback_watch.dart';
import '../../utils/video_controller_config.dart';

class CameraStreamTile extends StatefulWidget {
  final Camera camera;
  final Listenable? connectRequests;

  const CameraStreamTile({
    required this.camera,
    this.connectRequests,
    super.key,
  });

  @override
  State<CameraStreamTile> createState() => _CameraStreamTileState();
}

class _CameraStreamTileState extends State<CameraStreamTile> {
  static final Set<int> _activeTileIds = <int>{};
  static const int _maxConcurrentStreams = 3;

  @override
  void initState() {
    super.initState();
    widget.connectRequests?.addListener(_connectFromRequest);
  }

  @override
  void didUpdateWidget(covariant CameraStreamTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connectRequests == widget.connectRequests) return;
    oldWidget.connectRequests?.removeListener(_connectFromRequest);
    widget.connectRequests?.addListener(_connectFromRequest);
  }

  void _connectFromRequest() {
    if (!mounted || _isPlaying || _isConnecting) return;
    unawaited(_connect());
  }

  Player? _player;
  VideoController? _videoController;

  bool _isPlaying = false;
  bool _isConnecting = false;
  bool _hasError = false;
  bool _isMuted = true;
  bool _hasAudio = false;
  bool _audioFailed = false;
  bool _linkFailed = false;
  bool _videoFailed = false;
  bool _reconnecting = false;
  LivePlaybackWatch? _playbackWatch;

  Future<void> _connect() async {
    if (_isConnecting) return;
    if (_isPlaying && !_reconnecting) return;

    if (!widget.camera.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Câmera inativa. Ative-a nas configurações.')),
      );
      return;
    }

    if (!_activeTileIds.contains(widget.camera.id) &&
        _activeTileIds.length >= _maxConcurrentStreams) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Limite de live: apenas 3 câmeras ativas ao mesmo tempo.')),
      );
      return;
    }

    _playbackWatch?.cancel();
    _activeTileIds.add(widget.camera.id);
    setState(() {
      _isConnecting = true;
      _hasError = false;
      _hasAudio = false;
      _audioFailed = false;
      _linkFailed = false;
      _videoFailed = false;
    });

    try {
      _player = Player(configuration: const PlayerConfiguration(logLevel: MPVLogLevel.warn));
      _videoController = VideoController(
        _player!,
        configuration: getVideoControllerConfiguration(),
      );

      await _player!.setVolume(0);

      final streamUrl = widget.camera.activeRtspUrl;
      if (streamUrl.isEmpty) {
        throw Exception('Nenhuma URL RTSP válida configurada.');
      }
      if (!Camera.isValidRtspUrl(streamUrl)) {
        throw Exception('URL RTSP inválida.');
      }

      try {
        await applyLiveStreamProperties(_player!);
      } catch (e) {
        debugPrint('Erro ao definir propriedades nativas: $e');
      }

      _player!.stream.error.listen(_onPlayerError);
      _player!.stream.tracks.listen((tracks) {
        final hasAudio = tracks.audio.any((track) => track.id != 'auto' && track.id != 'no');
        if (!mounted || hasAudio == _hasAudio) return;
        setState(() => _hasAudio = hasAudio);
      });
      _player!.stream.width.listen((_) => _clearLinkAndVideoIfPictureReady());

      await _player!.open(Media(streamUrl), play: true);
      _armPlaybackWatch();

      if (mounted) {
        setState(() {
          _isPlaying = true;
          _isConnecting = false;
        });
      }
    } catch (e) {
      debugPrint('Erro ao conectar a câmera ${widget.camera.name}.');
      _releasePlayer(removeActiveId: true);
      if (mounted) {
        setState(() {
          _hasError = true;
          _isConnecting = false;
          _isPlaying = false;
        });
      }
    }
  }

  void _onPlayerError(String error) {
    debugPrint('Aviso no player da câmera ${widget.camera.name}: $error');
    if (!mounted || _player == null) return;
    final text = error.toLowerCase();
    final audioProblem = text.contains('audio');
    if (audioProblem) {
      if (!_audioFailed) setState(() => _audioFailed = true);
      return;
    }
    if (livePictureReady(_player!)) return;
    final linkProblem = text.contains('tcp') ||
        text.contains('udp') ||
        text.contains('timeout') ||
        text.contains('network') ||
        text.contains('connection') ||
        text.contains('rtsp');
    setState(() {
      if (linkProblem) _linkFailed = true;
      _videoFailed = true;
    });
  }

  void _clearLinkAndVideoIfPictureReady() {
    if (!mounted || _player == null || !livePictureReady(_player!)) return;
    if (!_linkFailed && !_videoFailed) return;
    setState(() {
      _linkFailed = false;
      _videoFailed = false;
    });
  }

  void _armPlaybackWatch() {
    _playbackWatch?.cancel();
    _playbackWatch = LivePlaybackWatch(
      player: () => _player,
      onFirstFrameTimeout: () {
        if (!mounted) return;
        setState(() {
          _linkFailed = true;
          _videoFailed = true;
        });
        unawaited(_reconnectAfterStall());
      },
      onStall: () {
        if (!mounted) return;
        setState(() {
          _videoFailed = true;
        });
        unawaited(_reconnectAfterStall());
      },
    )..start();
  }

  Future<void> _reconnectAfterStall() async {
    if (_reconnecting || !mounted) return;
    _reconnecting = true;
    debugPrint('Vídeo parado em ${widget.camera.name}; reconectando.');
    _isMuted = true;
    _releasePlayer(removeActiveId: false);
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _isConnecting = false;
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) {
      _reconnecting = false;
      return;
    }
    await _connect();
    _reconnecting = false;
  }

  void _releasePlayer({required bool removeActiveId}) {
    _playbackWatch?.cancel();
    _playbackWatch = null;
    if (removeActiveId) {
      _activeTileIds.remove(widget.camera.id);
    }
    _player?.dispose();
    _player = null;
    _videoController = null;
  }

  void _toggleMute() {
    if (_player == null || !mounted) return;
    final enableAudio = _isMuted;
    setState(() {
      _isMuted = !_isMuted;
    });
    unawaited(() async {
      try {
        await setLiveAudioEnabled(_player!, enableAudio);
        await _player!.setVolume(enableAudio ? 100 : 0);
      } catch (e) {
        debugPrint('Erro ao alterar áudio da câmera ${widget.camera.name}.');
      }
    }());
  }

  void _disconnect() {
    _reconnecting = false;
    _releasePlayer(removeActiveId: true);
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _isConnecting = false;
      });
    }
  }

  @override
  void dispose() {
    widget.connectRequests?.removeListener(_connectFromRequest);
    _reconnecting = false;
    _releasePlayer(removeActiveId: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF0C171D),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: AppConfig.accentColor, width: 1.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: _isPlaying && _videoController != null
          ? _buildPlayerView()
          : _buildConnectView(),
    );
  }

  Widget _buildConnectView() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _hasError ? Icons.error_outline : Icons.videocam_off_outlined,
            color: _hasError ? AppConfig.alertColor : AppConfig.accentColor.withValues(alpha: 0.92),
            size: 34,
          ),
          const SizedBox(height: 8),
          Text(
            widget.camera.name,
            style: const TextStyle(
              color: AppConfig.textColor,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          if (_hasError)
            const Text(
              'Erro de conexão',
              style: TextStyle(color: AppConfig.alertColor, fontSize: 11),
            ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _isConnecting ? null : _connect,
            icon: _isConnecting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow, size: 16),
            label: Text(_isConnecting ? 'Conectando...' : 'Conectar'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: const TextStyle(fontSize: 11),
              backgroundColor: AppConfig.accentColor,
              foregroundColor: AppConfig.backgroundColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerView() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: AppConfig.backgroundColor),
        Video(controller: _videoController!, fit: BoxFit.cover),

        StreamBuilder<bool>(
          stream: _player!.stream.buffering,
          builder: (context, snapshot) {
            final isBuffering = snapshot.data ?? false;
            final waiting = isBuffering && !_videoFailed && !livePictureReady(_player!);
            if (waiting) {
              return const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            }
            return const SizedBox.shrink();
          },
        ),

        Positioned(
          left: 8,
          bottom: 8,
          child: Row(
            children: [
              _signal(Icons.wifi, _linkFailed, 'Conexão'),
              const SizedBox(width: 4),
              _signal(Icons.videocam, _videoFailed, 'Vídeo'),
              if (_hasAudio) ...[
                const SizedBox(width: 4),
                _signal(Icons.volume_up, _audioFailed, 'Áudio'),
              ],
            ],
          ),
        ),

        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 38,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppConfig.backgroundColor.withAlpha(220), AppConfig.backgroundColor.withAlpha(0)],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.stop),
                  onPressed: _disconnect,
                  iconSize: 18,
                  color: Colors.white,
                  tooltip: 'Parar',
                  style: _compactButtonStyle,
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: (_linkFailed || _videoFailed)
                              ? AppConfig.alertColor
                              : AppConfig.accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.camera.name,
                          style: const TextStyle(
                            color: AppConfig.textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            shadows: [
                              Shadow(blurRadius: 2.0, color: AppConfig.backgroundColor),
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(_isMuted ? Icons.volume_off : Icons.volume_up),
                      onPressed: _toggleMute,
                      iconSize: 18,
                      color: AppConfig.textColor,
                      style: _compactButtonStyle,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _signal(IconData icon, bool failed, String tip) {
    return Tooltip(
      message: failed ? '$tip com falha' : tip,
      child: Icon(
        icon,
        size: 16,
        color: failed ? AppConfig.alertColor : Colors.white,
        shadows: const [Shadow(blurRadius: 3, color: Colors.black)],
      ),
    );
  }

  final ButtonStyle _compactButtonStyle = IconButton.styleFrom(
    backgroundColor: Colors.transparent,
    padding: EdgeInsets.zero,
    minimumSize: const Size(28, 28),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}
