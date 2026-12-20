import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_hub/models/camera.dart';
import 'package:sentinel_hub/utils/camera_grouping.dart';

Camera _camera(int id, String name, {String? group}) {
  return Camera(
    id: id,
    name: name,
    rtspUrl: 'rtsp://127.0.0.1/profile$id',
    groupName: group,
  );
}

void main() {
  test('cameras without a group stay as single entries', () {
    final entries = buildHomeCameraEntries([
      _camera(1, 'Portao'),
      _camera(2, 'Varanda'),
    ]);

    expect(entries, hasLength(2));
    expect(entries.every((entry) => !entry.isGroup), isTrue);
  });

  test('cameras with the same group become one home entry', () {
    final entries = buildHomeCameraEntries([
      _camera(1, 'Portao'),
      _camera(2, 'Varanda', group: 'Varanda'),
      _camera(3, 'Varanda2', group: ' varanda '),
    ]);

    expect(entries, hasLength(2));
    expect(entries.first.cameras.single.name, 'Portao');
    expect(entries.last.isGroup, isTrue);
    expect(entries.last.groupName, 'Varanda');
    expect(entries.last.cameras.map((camera) => camera.name), [
      'Varanda',
      'Varanda2',
    ]);
  });

  test('a group with only one camera stays a single tile', () {
    final entries = buildHomeCameraEntries([
      _camera(2, 'Varanda', group: 'Varanda'),
    ]);

    expect(entries, hasLength(1));
    expect(entries.single.isGroup, isFalse);
  });

  test('a camera with several RTSP URLs opens as one place', () {
    final camera = Camera(
      id: 2,
      name: 'Varanda',
      rtspUrl: 'rtsp://127.0.0.1/varanda',
      extraRtspUrls: const ['rtsp://127.0.0.1/varanda2'],
    );

    final entries = buildHomeCameraEntries([camera]);

    expect(entries, hasLength(1));
    expect(entries.single.isGroup, isTrue);
    expect(entries.single.groupName, 'Varanda');
    expect(entries.single.cameras.map((view) => view.activeRtspUrl), [
      'rtsp://127.0.0.1/varanda',
      'rtsp://127.0.0.1/varanda2',
    ]);
  });

  test('saved cameras keep extra RTSP URLs', () {
    final camera = Camera.fromJson({
      'id': 2,
      'name': 'Varanda',
      'rtspUrl': 'rtsp://127.0.0.1/varanda',
      'extraRtspUrls': ['rtsp://127.0.0.1/varanda2'],
    });

    expect(camera.liveRtspUrls, [
      'rtsp://127.0.0.1/varanda',
      'rtsp://127.0.0.1/varanda2',
    ]);
  });

  test('saved cameras keep the group name', () {
    final camera = Camera.fromJson({
      'id': 2,
      'name': 'Varanda',
      'rtspUrl': 'rtsp://127.0.0.1/profile1',
      'groupName': 'Varanda',
    });

    expect(camera.normalizedGroupName, 'Varanda');
    expect(camera.toJson()['groupName'], 'Varanda');
  });
}
