import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';

void main() {
  setUp(() => ApiService.mockMode = true);
  tearDown(() => ApiService.mockMode = false);

  group('UserService.getUser', () {
    test('keeps unfollowed initial member reachable via getUser', () async {
      await UserService().unfollowUser(4);
      final user = await UserService().getUser(4);
      expect(user.username, 'Sarah.L');
      await UserService().followUser(4);
    });

    test('returns public fields only for a known member', () async {
      final user = await UserService().getUser(2);
      expect(user.id, 2);
      expect(user.username, 'Camille.B');
      expect(user.email, isNull);
    });

    test('throws UserNotFoundException on HTTP 404', () async {
      await expectLater(
        UserService().getUser(999),
        throwsA(isA<UserNotFoundException>()),
      );
    });

    test(
      'throws a generic Exception (not UserNotFoundException) on non-404 error',
      () async {
        ApiService.mockMode = false;
        final client = MockClient((_) async => http.Response('{}', 400));
        await expectLater(
          http.runWithClient(() => UserService().getUser(2), () => client),
          throwsA(
            isA<Exception>().having(
              (e) => e is UserNotFoundException,
              'isUserNotFound',
              isFalse,
            ),
          ),
        );
      },
    );
  });

  group('UserService.searchUsers', () {
    test('matches the username prefix in any case', () async {
      for (final query in ['ca', 'CA', 'Camille']) {
        final users = await UserService().searchUsers(query);
        expect(users.map((u) => u.username), ['Camille.B']);
      }
    });

    test('returns an empty list when nothing matches', () async {
      expect(await UserService().searchUsers('zz'), isEmpty);
    });

    test('returns public fields only (no email)', () async {
      final res = MockDataService().handleGet('/users/search?q=ma');
      expect(res.body, contains('Marc.V'));
      expect(res.body, isNot(contains('email')));
    });

    test('throws on a query the API rejects', () async {
      expect(UserService().searchUsers('a'), throwsException);
    });
  });
}
