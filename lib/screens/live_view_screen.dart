import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../config/app_config.dart';
import '../models/camera.dart';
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
  Timer? _pictureWatch;
  var _reopenAttempts = 0;
  String? _pictureError;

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
      _armPictureWatch(streamUrl);
    } catch (e) {
      debugPrint('Erro ao inicializar LiveView RTSP: $e');
      if (!mounted) return;
      // Opcional: Mostrar um erro para o usuário se o widget ainda estiver montado
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar o vídeo: ${e.toString()}')),
      );
    }
  }

  void _armPictureWatch(String streamUrl) {
    _pictureWatch?.cancel();
    _pictureWatch = Timer(const Duration(seconds: 12), () async {
      if (!mounted || livePictureReady(_player)) return;
      if (_reopenAttempts < 1) {
        _reopenAttempts++;
        try {
          await _player.open(Media(streamUrl), play: true);
        } catch (e) {
          debugPrint('Erro ao reabrir o RTSP: $e');
        }
        if (mounted) _armPictureWatch(streamUrl);
        return;
      }
      if (!mounted) return;
      setState(() {
        _pictureError = 'Sem imagem. O Wi-Fi ou o DVR não entregou o vídeo.';
      });
    });
  }

  @override
  void dispose() {
    _pictureWatch?.cancel();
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
