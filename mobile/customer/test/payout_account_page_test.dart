import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/payout_account_page.dart';
import 'package:main/services/auth_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
    });
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  testWidgets('payout account shows no-account state and approval notice',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/me/payout-account');
        return http.Response(
          jsonEncode({'payoutAccount': null}),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Not submitted'), findsOneWidget);
    expect(find.text('Add payout account'), findsOneWidget);
    expect(
      find.text(
        'A new or replaced payout account requires admin approval before withdrawals are allowed.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('bank account validates required fields',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({'payoutAccount': null}),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ahmed Hassan');
    await tester.tap(find.text('Save payout account'));
    await tester.pump();

    expect(find.text('Enter the bank name.'), findsOneWidget);
    expect(find.text('Enter the bank account number.'), findsOneWidget);
  });

  testWidgets('mobile wallet submission omits bankName and prevents duplicates',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var putCalls = 0;
    var firstPut = true;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'payoutAccount': null}),
            200,
          );
        }
        putCalls++;
        if (firstPut) {
          firstPut = false;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['method'], 'wallet');
        expect(body['holderName'], 'Mona Ali');
        expect(body['accountNumber'], '01012345678');
        expect(body.containsKey('bankName'), isFalse);
        return http.Response(
          jsonEncode({
            'payoutAccount': {
              'method': 'wallet',
              'holderName': 'Mona Ali',
              'bankName': 'Vodafone Cash',
              'accountLast4': '5678',
              'status': 'pending',
            },
          }),
          201,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bank account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mobile wallet').last);
    await tester.pump();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Mona Ali');
    await tester.enterText(fields.at(2), '01012345678');

    await tester.tap(find.text('Save payout account'));
    await tester.tap(find.text('Save payout account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();

    expect(putCalls, 1);
  });

  testWidgets('successful save refreshes pending status and shows success',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var getCalls = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') {
          getCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['method'], 'bank_account');
          expect(body['holderName'], 'Ahmed Hassan');
          expect(body['bankName'], 'National Bank');
          expect(
            body['accountNumber'],
            'EG380019000500000000263180002',
          );
          return http.Response(
            jsonEncode({
              'payoutAccount': getCalls == 1
                  ? null
                  : {
                      'method': 'bank_account',
                      'holderName': 'Ahmed Hassan',
                      'bankName': 'National Bank',
                      'accountLast4': '180002',
                      'status': 'pending',
                    },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'payoutAccount': {
              'method': 'bank_account',
              'holderName': 'Ahmed Hassan',
              'bankName': 'National Bank',
              'accountLast4': '180002',
              'status': 'pending',
            },
          }),
          201,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ahmed Hassan');
    await tester.enterText(fields.at(1), 'National Bank');
    await tester.enterText(
      fields.at(2),
      'EG38 0019-000500000000263180002',
    );
    await tester.tap(find.text('Save payout account'));
    await tester.pumpAndSettle();

    expect(getCalls, 2);
    expect(find.text('Pending admin approval'), findsOneWidget);
    expect(
      find.text(
        'Payout account saved. It will be reviewed by an admin.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('failed save shows actual backend error',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'payoutAccount': null}),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'INVALID_INPUT',
              'message': 'The account holder name is invalid.',
              'field': 'holderName',
            },
          }),
          400,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '??');
    await tester.enterText(fields.at(1), 'National Bank');
    await tester.enterText(fields.at(2), '123456');
    await tester.tap(find.text('Save payout account'));
    await tester.pumpAndSettle();

    expect(
      find.text('The account holder name is invalid.'),
      findsWidgets,
    );
  });

  testWidgets('rejected payout account displays rejection reason',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'payoutAccount': {
              'method': 'bank_account',
              'holderName': 'Ahmed Hassan',
              'bankName': 'National Bank',
              'accountLast4': '180002',
              'status': 'rejected',
              'rejectionReason': 'Name mismatch',
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Reason: Name mismatch'), findsOneWidget);
  });

  testWidgets('payout method dropdown fits a narrow screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({'payoutAccount': null}),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payout method'), findsOneWidget);
    expect(find.text('Bank account'), findsOneWidget);
    await tester.tap(find.text('Bank account'));
    await tester.pumpAndSettle();
    expect(find.text('Mobile wallet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account number follows backend format validation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({'payoutAccount': null}),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PayoutAccountPage()),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ahmed Hassan');
    await tester.enterText(fields.at(1), 'National Bank');
    await tester.enterText(fields.at(2), '123');
    await tester.tap(find.text('Save payout account'));
    await tester.pump();

    expect(
      find.text(
        'Account number must be 6 to 34 letters or numbers.',
      ),
      findsOneWidget,
    );
  });
}
