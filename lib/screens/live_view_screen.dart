import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../config/app_config.dart';
import '../models/camera.dart';
import '../utils/live_playback_watch.dart';
import '../utils/video_controller_config.dart';

class LiveViewScreen extends StatefulWidget {
  final Camera camera;

  const LiveViewScreen({required this.camera, super.key});

  @override
  State<LiveViewScreen> createState() => _LiveViewScreenState();
}

class _LiveViewScreenState extends State<LiveViewScreen> {
  late final Player _player;
  late final VideoController _videoController;
  LivePlaybackWatch? _playbackWatch;
  String? _pictureError;
  bool _reopening = false;

  @override
  void initState() {
    super.initState();
    // 1. Instancia o player básico
    _player = Player(
      configuration: const PlayerConfiguration(
        logLevel: MPVLogLevel.warn,
      ),
    );
    _videoController = VideoController(
      _player,
      configuration: getVideoControllerConfiguration(),
    );

    // 2. Inicialização assíncrona garantindo o CPU decoding prévio
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      await applyLiveStreamProperties(_player);

      // Substream quando existir: o fluxo principal estoura o decode do celular
      // de noite, quando o infravermelho aumenta a taxa de bits.
      final streamUrl = widget.camera.activeRtspUrl;
      await _player.open(Media(streamUrl), play: true);
      _armPlaybackWatch();
    } catch (e) {
      debugPrint('Erro ao inicializar LiveView RTSP: $e');
      if (!mounted) return;
      // Opcional: Mostrar um erro para o usuário se o widget ainda estiver montado
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar o vídeo: ${e.toString()}')),
      );
    }
  }

  void _armPlaybackWatch() {
    _playbackWatch?.cancel();
    _playbackWatch = LivePlaybackWatch(
      player: () => _player,
      onFirstFrameTimeout: () {
        if (!mounted) return;
        setState(() {
          _pictureError = 'Sem imagem. O Wi-Fi ou o DVR não entregou o vídeo.';
        });
        unawaited(_reopenAfterStall());
      },
      onStall: () {
        if (!mounted) return;
        unawaited(_reopenAfterStall());
      },
    )..start();
  }

  Future<void> _reopenAfterStall() async {
    if (_reopening || !mounted) return;
    _reopening = true;
    debugPrint('Vídeo parado em ${widget.camera.name}; reconectando.');
    try {
      await _player.stop();
      await applyLiveStreamProperties(_player);
      await _player.open(Media(widget.camera.activeRtspUrl), play: true);
      if (mounted) {
        setState(() => _pictureError = null);
      }
    } catch (e) {
      debugPrint('Erro ao reconectar LiveView RTSP: $e');
    } finally {
      _reopening = false;
      if (mounted) _armPlaybackWatch();
    }
  }

  @override
  void dispose() {
    _playbackWatch?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.camera.name),
        backgroundColor: AppConfig.cardColor,
        elevation: 0,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Container(color: AppConfig.backgroundColor),
          Video(controller: _videoController),
          StreamBuilder<int?>(
            stream: _player.stream.width,
            builder: (context, widthSnapshot) {
              final width = widthSnapshot.data ?? _player.state.width ?? 0;
              if (width > 0 || _pictureError != null) {
                return const SizedBox.shrink();
              }
              return const Center(child: CircularProgressIndicator());
            },
          ),
          if (_pictureError != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _pictureError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppConfig.textColor),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
