import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/wallet_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/auth_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
      'wasla_user_data': jsonEncode({
        'roles': ['customer'],
      }),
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

  testWidgets('Home refreshes wallet and default payment from the server',
      (tester) async {
    var walletRequests = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/me/wallet') {
          walletRequests++;
          return http.Response(
            jsonEncode({
              'wallet': {
                'balance': walletRequests == 1 ? '100.00' : '200.00',
                'available': walletRequests == 1 ? '100.00' : '200.00',
                'pendingTopups': {'count': 0, 'amount': '0.00'},
                'pendingWithdrawal': null,
                'defaultPaymentMethod':
                    walletRequests == 1 ? null : 'wallet',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog') {
          return http.Response(jsonEncode({
            'categories': <dynamic>[],
            'vehicleTypes': <dynamic>[],
          }), 200);
        }
        if (request.url.path == '/api/me/notifications/unread-count') {
          return http.Response(jsonEncode({'count': 0}), 200);
        }
        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen(isPreview: true)),
    );
    await tester.pumpAndSettle();
    expect(walletRequests, greaterThan(0));
    final requestsBeforeRefresh = walletRequests;

    await HomeScreenState.instance!.refreshWalletAndDefaultPayment();
    await tester.pump();
    expect(walletRequests, requestsBeforeRefresh + 1);
  });
}
