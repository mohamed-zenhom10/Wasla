import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/payment_methods_page.dart';
import 'package:main/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
    });
    SharedPreferences.setMockInitialValues({
      'default_payment_method': 'cash',
    });
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  testWidgets('null server default ignores stale local preference',
      (tester) async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'wallet': {
                'balance': '100.00',
                'available': '100.00',
                'pendingTopups': {'count': 0, 'amount': '0.00'},
                'pendingWithdrawal': null,
                'defaultPaymentMethod': null,
              },
            }),
            200,
          );
        }
        return http.Response('{}', 500);
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PaymentMethodsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('No default'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);

    await tester.tap(find.text('No default'));
    await tester.pump();
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
  });

  testWidgets('cash and no-default cannot remain selected together',
      (tester) async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'wallet': {
              'balance': '100.00',
              'available': '100.00',
              'pendingTopups': {'count': 0, 'amount': '0.00'},
              'pendingWithdrawal': null,
              'defaultPaymentMethod': 'cash',
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PaymentMethodsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    await tester.tap(find.text('No default'));
    await tester.pump();
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);

    await tester.tap(find.text('Cash'));
    await tester.pump();
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
  });

  testWidgets('saving no-default sends null to the backend',
      (tester) async {
    String? sentMethod = 'unset';
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'wallet': {
                'balance': '100.00',
                'available': '100.00',
                'pendingTopups': {'count': 0, 'amount': '0.00'},
                'pendingWithdrawal': null,
                'defaultPaymentMethod': 'cash',
              },
            }),
            200,
          );
        }
        sentMethod =
            (jsonDecode(request.body) as Map<String, dynamic>)['method'];
        return http.Response(
          jsonEncode({
            'wallet': {
              'balance': '100.00',
              'available': '100.00',
              'pendingTopups': {'count': 0, 'amount': '0.00'},
              'pendingWithdrawal': null,
              'defaultPaymentMethod': null,
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: PaymentMethodsPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('No default'));
    await tester.pump();
    await tester.tap(find.text('Save payment method'));
    await tester.pumpAndSettle();

    expect(sentMethod, isNull);
  });
}
