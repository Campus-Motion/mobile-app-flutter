import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  const production = 'https://api.campusmotion.ch';

  group('ApiService.resolveBaseUrl', () {
    test('a release build with no override uses production', () {
      expect(
        ApiService.resolveBaseUrl(releaseMode: true, override: production),
        production,
      );
    });

    test('a release build accepts the staging API', () {
      expect(
        ApiService.resolveBaseUrl(
          releaseMode: true,
          override: ApiService.stagingBaseUrl,
        ),
        ApiService.stagingBaseUrl,
      );
    });

    test('a release build ignores any other server', () {
      for (final other in [
        'http://localhost:3000',
        'https://api.staging.campusmotion.ch.evil.example',
        'https://evil.example',
        '',
      ]) {
        expect(
          ApiService.resolveBaseUrl(releaseMode: true, override: other),
          production,
          reason: other,
        );
      }
    });

    test('a debug or profile build accepts any server', () {
      expect(
        ApiService.resolveBaseUrl(
          releaseMode: false,
          override: 'http://localhost:3000',
        ),
        'http://localhost:3000',
      );
    });
  });
}
