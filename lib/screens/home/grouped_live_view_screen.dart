import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../config/app_config.dart';
import '../../models/camera.dart';
import '../../utils/live_playback_watch.dart';
import '../../utils/video_controller_config.dart';

class GroupedLiveViewScreen extends StatelessWidget {
  const GroupedLiveViewScreen({
    super.key,
    required this.groupName,
    required this.cameras,
  });

  final String groupName;
  final List<Camera> cameras;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF07141A),
        elevation: 0,
        title: Text(
          groupName,
          style: const TextStyle(
            color: AppConfig.textColor,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ),
      body: wide
          ? Row(
              children: [
                for (var i = 0; i < cameras.length; i++) ...[
                  if (i > 0) const VerticalDivider(width: 1, color: Color(0xFF1D2A31)),
                  Expanded(child: _GroupedCameraPane(camera: cameras[i])),
                ],
              ],
            )
          : Column(
              children: [
                for (var i = 0; i < cameras.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: Color(0xFF1D2A31)),
                  Expanded(child: _GroupedCameraPane(camera: cameras[i])),
                ],
              ],
            ),
    );
  }
}

class _GroupedCameraPane extends StatefulWidget {
  const _GroupedCameraPane({required this.camera});

  final Camera camera;

  @override
  State<_GroupedCameraPane> createState() => _GroupedCameraPaneState();
}

class _GroupedCameraPaneState extends State<_GroupedCameraPane> {
  Player? _player;
  VideoController? _videoController;
  LivePlaybackWatch? _playbackWatch;
  bool _ready = false;
  bool _failed = false;
  bool _reopening = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final streamUrl = widget.camera.activeRtspUrl;
    if (!Camera.isValidRtspUrl(streamUrl)) {
      if (mounted) setState(() => _failed = true);
      return;
    }

    final player = Player();
    final controller = VideoController(
      player,
      configuration: getVideoControllerConfiguration(),
    );
    _player = player;
    _videoController = controller;

    try {
      await player.setVolume(0);
      await applyLiveStreamProperties(player);
      await player.open(Media(streamUrl), play: true);
      _armPlaybackWatch();
      if (mounted) {
        setState(() {
          _ready = true;
          _failed = false;
        });
      }
    } catch (e) {
      debugPrint('Erro ao abrir ${widget.camera.name} no grupo.');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _armPlaybackWatch() {
    _playbackWatch?.cancel();
    final player = _player;
    if (player == null) return;
    _playbackWatch = LivePlaybackWatch(
      player: () => _player,
      onFirstFrameTimeout: () {
        if (!mounted) return;
        setState(() => _failed = true);
        unawaited(_reopenAfterStall());
      },
      onStall: () {
        if (!mounted) return;
        unawaited(_reopenAfterStall());
      },
    )..start();
  }

  Future<void> _reopenAfterStall() async {
    final player = _player;
    if (_reopening || !mounted || player == null) return;
    _reopening = true;
    try {
      await player.stop();
      await applyLiveStreamProperties(player);
      await player.open(Media(widget.camera.activeRtspUrl), play: true);
      if (mounted) setState(() => _failed = false);
    } catch (e) {
      debugPrint('Erro ao reconectar ${widget.camera.name} no grupo.');
    } finally {
      _reopening = false;
      if (mounted) _armPlaybackWatch();
    }
  }

  @override
  void dispose() {
    _playbackWatch?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _videoController;
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: Colors.black),
        if (_ready && controller != null)
          Video(controller: controller, fit: BoxFit.contain)
        else if (_failed)
          Center(
            child: Text(
              '${widget.camera.name} indisponível',
              style: const TextStyle(color: AppConfig.textColor),
            ),
          )
        else
          const Center(child: CircularProgressIndicator()),
        Positioned(
          left: 12,
          top: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: Colors.black.withAlpha(140),
            child: Text(
              widget.camera.name,
              style: const TextStyle(
                color: AppConfig.textColor,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
