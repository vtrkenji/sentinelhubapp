import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_hub/services/update_service.dart';

void main() {
  test('aviso só quando a tag é outra versão', () {
    expect(appUpdateAvailable('1.1.18', 'v1.1.19'), isTrue);
    expect(appUpdateAvailable('v1.1.19', 'v1.1.19'), isFalse);
    expect(appUpdateAvailable('1.1.19', ''), isFalse);
  });
}
