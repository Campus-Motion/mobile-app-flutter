import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/widgets/user_search_field.dart';

User _user(int id, String username) =>
    User(id: id, username: username, role: 'user', createdAt: DateTime(2026));

void main() {
  Future<void> pump(
    WidgetTester tester,
    Future<List<User>> Function(String) onSearch, {
    bool shrinkWrap = false,
  }) async {
    final field = UserSearchField(
      shrinkWrap: shrinkWrap,
      onSearch: onSearch,
      resultBuilder: (context, user) => Text('result ${user.username}'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: shrinkWrap
              ? SingleChildScrollView(child: field)
              : Column(children: [Expanded(child: field)]),
        ),
      ),
    );
  }

  testWidgets('shows the hint until 2 letters, then debounced results', (
    tester,
  ) async {
    final queries = <String>[];
    await pump(tester, (q) async {
      queries.add(q);
      return [_user(2, 'Camille.B')];
    });

    expect(find.text('Type at least 2 letters of a username.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'c');
    await tester.pump(const Duration(milliseconds: 400));
    expect(queries, isEmpty);

    await tester.enterText(find.byType(TextField), 'ca');
    await tester.enterText(find.byType(TextField), 'cam');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(queries, ['cam']);
    expect(find.text('result Camille.B'), findsOneWidget);
  });

  testWidgets('shows loading, then an empty state', (tester) async {
    final completer = Completer<List<User>>();
    await pump(tester, (_) => completer.future, shrinkWrap: true);

    await tester.enterText(find.byType(TextField), 'zz');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const []);
    await tester.pump();
    expect(find.text('No members match "zz"'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows an error with retry in a scrolling screen', (
    tester,
  ) async {
    var calls = 0;
    await pump(tester, (_) async {
      calls++;
      if (calls == 1) throw Exception('offline');
      return [_user(3, 'Marc.V')];
    }, shrinkWrap: true);

    await tester.enterText(find.byType(TextField), 'ma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Search is unavailable right now.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('result Marc.V'), findsOneWidget);
    expect(calls, 2);
  });
}
