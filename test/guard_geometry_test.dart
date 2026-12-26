import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_hub/services/guard_service.dart';

void main() {
  test('geometry keeps zones and only changes the balcony switch', () {
    final body = geometryBody({
      'id': 2,
      'ignoreZones': [
        [
          [0.0, 0.0],
          [0.2, 0.0],
          [0.2, 0.1]
        ]
      ],
      'includeZones': [],
      'tripwires': [
        {
          'name': 'porta',
          'line': [
            [0.1, 0.2],
            [0.3, 0.4]
          ],
          'direction': 'both'
        }
      ],
      'loiterSeconds': null,
      'loiterZone': [],
      'behaviorOnly': false,
    }, {
      'behaviorOnly': true
    });
    expect(body['behavior_only'], isTrue);
    expect(body['loiter_seconds'], isNull);
    expect(body['tripwires'], hasLength(1));
    expect(body['ignore_zones'], isNotEmpty);
  });

  test('turning the gate watch on sets five seconds and keeps the line', () {
    final body = geometryBody({
      'id': 1,
      'ignoreZones': [],
      'includeZones': [],
      'tripwires': [
        {'name': 'portão 1', 'line': [], 'direction': 'both'}
      ],
      'loiterSeconds': null,
      'loiterZone': [
        [0.2, 0.2],
        [0.8, 0.2],
        [0.8, 0.7]
      ],
      'behaviorOnly': true,
    }, {
      'loiterSeconds': 5,
      'behaviorOnly': true
    });
    expect(body['loiter_seconds'], 5);
    expect(body['behavior_only'], isTrue);
    expect(body['loiter_zone'], hasLength(3));
    expect((body['tripwires'] as List).single['name'], 'portão 1');
  });

  test('panel uri uses the saved Guard address without a token', () {
    expect(
      guardPanelUri('https://ktsentinelhubapp.duckdns.org:8443/'),
      Uri.parse('https://ktsentinelhubapp.duckdns.org:8443'),
    );
    expect(
      guardPanelUri('http://192.168.15.200:8765'),
      Uri.parse('http://192.168.15.200:8765'),
    );
    expect(guardPanelUri(''), isNull);
    expect(guardPanelUri('ftp://example'), isNull);
  });
}
