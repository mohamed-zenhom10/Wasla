import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/wallet_page.dart';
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

  testWidgets('wallet balance can be refreshed from the server', (
    tester,
  ) async {
    var requests = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/me/wallet');
        requests++;
        return http.Response(
          jsonEncode({
            'wallet': {
              'balance': requests == 1 ? '100.00' : '200.00',
              'available': requests == 1 ? '100.00' : '200.00',
              'pendingTopups': {'count': 0, 'amount': '0.00'},
              'pendingWithdrawal': null,
              'defaultPaymentMethod': 'cash',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    await tester.pumpWidget(const MaterialApp(home: WalletPage()));
    await tester.pumpAndSettle();
    expect(find.text('Balance: 100.00 EGP'), findsOneWidget);

    await tester.tap(find.byTooltip('Refresh wallet'));
    await tester.pumpAndSettle();

    expect(requests, 2);
    expect(find.text('Balance: 200.00 EGP'), findsOneWidget);
  });
}
