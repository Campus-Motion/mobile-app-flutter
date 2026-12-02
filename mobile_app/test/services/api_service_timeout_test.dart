import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/api_service.dart';

/// Starts [call] against a server that never answers, lets [elapse] pass on the
/// test clock and returns what the call threw, or null while it is pending.
Future<Object?> _failureAfter(
  WidgetTester tester,
  Future<http.Response> Function() call,
  Duration elapse,
) async {
  Object? error;
  http.runWithClient(
    () => call().then<void>((_) {}, onError: (Object e) => error = e),
    () => MockClient((_) => Completer<http.Response>().future),
  );
  await tester.pump(elapse);
  return error;
}

void main() {
  setUp(() {
    ApiService.mockMode = false;
  });

  final justOver = ApiService.requestTimeout + const Duration(seconds: 1);
  final justUnder = ApiService.requestTimeout - const Duration(seconds: 1);
  final api = ApiService();

  final calls = <String, Future<http.Response> Function()>{
    'get': () => api.get('/users/me'),
    'post': () => api.post('/activities', {'title': 'Run'}),
    'put': () => api.put('/users/me', {'username': 'robin'}),
    'delete': () => api.delete('/activities/1'),
  };

  for (final entry in calls.entries) {
    testWidgets('${entry.key} fails with a TimeoutException when the server '
        'never answers', (tester) async {
      final error = await _failureAfter(tester, entry.value, justOver);

      expect(error, isA<TimeoutException>());
    });
  }

  testWidgets('a request is still pending just before the timeout', (
    tester,
  ) async {
    final error = await _failureAfter(tester, calls['get']!, justUnder);

    expect(error, isNull);
    await tester.pump(justOver);
  });

  testWidgets('get accepts a longer timeout than the default', (tester) async {
    Future<http.Response> heatmap() =>
        api.get('/activities/heatmap', timeout: const Duration(seconds: 40));

    final error = await _failureAfter(tester, heatmap, justOver);

    expect(error, isNull);
    await tester.pump(const Duration(seconds: 40));
  });
}
