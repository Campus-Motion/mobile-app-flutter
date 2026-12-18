import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/news_service.dart';

// Public event and news reads are rate-limited by the backend (60 a minute
// per address); its 429 message must reach the user, not a generic retry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => ApiService.mockMode = false);

  const message = 'Too many requests. Wait a minute and try again.';

  Future<Object?> errorOf(Future<Object?> Function() load) =>
      http.runWithClient(
        () async {
          try {
            await load();
            return null;
          } catch (e) {
            return e;
          }
        },
        () => MockClient(
          (_) async => http.Response(
            json.encode({'message': message}),
            429,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );

  final loads = <String, Future<Object?> Function()>{
    'getEvents': () => EventService().getEvents(),
    'getEvent': () => EventService().getEvent(1),
    'getParticipants': () => EventService().getParticipants(1),
    'fetchLatestNews': () => NewsService().fetchLatestNews(),
  };

  for (final entry in loads.entries) {
    test('${entry.key} passes the 429 message through', () async {
      final error = await errorOf(entry.value);
      expect(error, isA<UserFacingException>());
      expect(friendlyErrorMessage(error!), message);
    });
  }
}
