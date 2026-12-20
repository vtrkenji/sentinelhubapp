import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../models/camera.dart';
import 'camera_stream_tile.dart';
import 'grouped_live_view_screen.dart';

class CameraGroupCard extends StatelessWidget {
  const CameraGroupCard({
    super.key,
    required this.groupName,
    required this.cameras,
  });

  final String groupName;
  final List<Camera> cameras;

  void _openLive(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupedLiveViewScreen(
          groupName: groupName,
          cameras: cameras,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    final tileHeight = wide ? 240.0 : 210.0;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C171D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(10)),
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
                  groupName,
                  style: const TextStyle(
                    color: AppConfig.textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _openLive(context),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Abrir live'),
                style: TextButton.styleFrom(
                  foregroundColor: AppConfig.accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (wide)
            SizedBox(
              height: tileHeight,
              child: Row(
                children: [
                  for (var i = 0; i < cameras.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: CameraStreamTile(
                        key: ValueKey(cameras[i].id),
                        camera: cameras[i],
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < cameras.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  SizedBox(
                    height: tileHeight,
                    child: CameraStreamTile(
                      key: ValueKey(cameras[i].id),
                      camera: cameras[i],
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
