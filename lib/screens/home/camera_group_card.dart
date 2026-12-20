import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../models/camera.dart';
import 'camera_stream_tile.dart';

class CameraGroupCard extends StatefulWidget {
  const CameraGroupCard({
    super.key,
    required this.groupName,
    required this.cameras,
  });

  final String groupName;
  final List<Camera> cameras;

  @override
  State<CameraGroupCard> createState() => _CameraGroupCardState();
}

class _CameraGroupCardState extends State<CameraGroupCard> {
  final ValueNotifier<int> _connectAll = ValueNotifier<int>(0);

  @override
  void dispose() {
    _connectAll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C171D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppConfig.accentColor.withAlpha(90)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.video_library_outlined,
                  color: AppConfig.accentColor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.groupName,
                  style: const TextStyle(
                    color: AppConfig.textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _connectAll.value++,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Conectar todas'),
                style: TextButton.styleFrom(
                  foregroundColor: AppConfig.accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < widget.cameras.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _tile(widget.cameras[i])),
                ],
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < widget.cameras.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _tile(widget.cameras[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _tile(Camera camera) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: CameraStreamTile(
        key: ValueKey(camera.id),
        camera: camera,
        connectRequests: _connectAll,
      ),
    );
  }
}
