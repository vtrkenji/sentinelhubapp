import '../models/camera.dart';

/// Um item da home: câmera solta ou grupo com duas ou mais câmeras.
class HomeCameraEntry {
  const HomeCameraEntry({
    required this.cameras,
    this.groupName,
  });

  final String? groupName;
  final List<Camera> cameras;

  bool get isGroup => groupName != null && cameras.length > 1;
}

/// Junta câmeras com o mesmo grupo e mantém a ordem da primeira aparição.
List<HomeCameraEntry> buildHomeCameraEntries(List<Camera> cameras) {
  final entries = <HomeCameraEntry>[];
  final grouped = <String, List<Camera>>{};
  final seenGroups = <String>{};

  for (final camera in cameras) {
    final group = camera.normalizedGroupName;
    if (group == null || camera.liveViews.length > 1) continue;
    grouped.putIfAbsent(group.toLowerCase(), () => <Camera>[]).add(camera);
  }

  for (final camera in cameras) {
    final views = camera.liveViews;
    if (views.length > 1) {
      entries.add(HomeCameraEntry(groupName: camera.name, cameras: views));
      continue;
    }

    final group = camera.normalizedGroupName;
    if (group == null) {
      entries.add(HomeCameraEntry(cameras: [camera]));
      continue;
    }

    final key = group.toLowerCase();
    if (!seenGroups.add(key)) continue;

    final members = grouped[key] ?? [camera];
    if (members.length < 2) {
      entries.add(HomeCameraEntry(cameras: members));
    } else {
      entries.add(HomeCameraEntry(groupName: group, cameras: members));
    }
  }

  return entries;
}
