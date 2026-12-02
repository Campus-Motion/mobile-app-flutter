import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/api_service.dart';

/// How a request ended: still pending, failed, or completed with a response.
typedef _Outcome = ({bool settled, Object? error});

/// A client whose server never answers.
http.Client _silentServer() =>
    MockClient((_) => Completer<http.Response>().future);

/// Starts [call] against a server that never answers, lets [elapse] pass on the
/// test clock and reports whether the call has ended and how.
Future<_Outcome> _outcomeAfter(
  WidgetTester tester,
  Future<http.Response> Function() call,
  Duration elapse,
) async {
  var settled = false;
  Object? error;
  http.runWithClient(
    () => call().then<void>(
      (_) => settled = true,
      onError: (Object e) {
        settled = true;
        error = e;
      },
    ),
    _silentServer,
  );
  await tester.pump(elapse);
  return (settled: settled, error: error);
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
      final outcome = await _outcomeAfter(tester, entry.value, justOver);

      expect(outcome.settled, isTrue);
      expect(outcome.error, isA<TimeoutException>());
    });
  }

  testWidgets('a request is still pending just before the default timeout', (
    tester,
  ) async {
    final outcome = await _outcomeAfter(tester, calls['get']!, justUnder);

    expect(outcome.settled, isFalse);
    await tester.pump(justOver);
  });

  testWidgets('a longer timeout on get is honoured, then still enforced', (
    tester,
  ) async {
    var settled = false;
    Object? error;
    http.runWithClient(
      () => api
          .get('/activities/heatmap', timeout: const Duration(seconds: 40))
          .then<void>(
            (_) => settled = true,
            onError: (Object e) {
              settled = true;
              error = e;
            },
          ),
      _silentServer,
    );

    await tester.pump(justOver);
    expect(settled, isFalse, reason: 'past the default, before the override');

    await tester.pump(const Duration(seconds: 10));
    expect(settled, isTrue);
    expect(error, isA<TimeoutException>());
  });
}
