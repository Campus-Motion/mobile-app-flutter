import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  test('debug builds never accept a bad certificate from the API host', () {
    final apiHost = Uri.parse(ApiService.baseUrl).host;

    expect(acceptDebugCertificate(apiHost), isFalse);
  });

  test('debug builds still tolerate bad certificates from other hosts', () {
    expect(acceptDebugCertificate('tile.openstreetmap.org'), isTrue);
  });
}
