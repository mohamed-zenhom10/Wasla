import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/services/auth_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  test('login persists access and refresh tokens', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/auth/login');
        return http.Response(
          jsonEncode({
            'accessToken': 'access-1',
            'refreshToken': 'refresh-1',
            'expiresIn': 900,
            'user': {
              'id': '12',
              'fullName': 'Customer',
              'roles': ['customer'],
            },
          }),
          200,
        );
      }),
    );

    final result = await AuthService.login(
      email: 'customer@example.com',
      password: 'Password1',
    );

    expect(result.success, isTrue);
    expect(result.session?.token, 'access-1');
    expect(result.session?.refreshToken, 'refresh-1');

    final storage = const FlutterSecureStorage();
    expect(await storage.read(key: 'wasla_auth_token'), 'access-1');
    expect(await storage.read(key: 'wasla_refresh_token'), 'refresh-1');
    expect(await storage.read(key: 'wasla_token_expiry'), isNotNull);
  });

  test('login succeeds for a customer with multiple roles', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'accessToken': 'multi-access',
            'refreshToken': 'multi-refresh',
            'expiresIn': 900,
            'user': {
              'id': '12',
              'roles': ['driver', 'customer'],
            },
          }),
          200,
        );
      }),
    );

    final result = await AuthService.login(
      email: 'customer@example.com',
      password: 'password',
    );

    expect(result.success, isTrue);
  });

  test('login rejects missing or malformed customer roles', () async {
    for (final roles in <Object?>[
      null,
      '',
      <Object>[],
      <Object>['driver'],
      <Object>[1, 'admin'],
      'customer',
    ]) {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          return http.Response(
            jsonEncode({
              'accessToken': 'invalid-access',
              'refreshToken': 'invalid-refresh',
              'expiresIn': 900,
              'user': {'id': '12', 'roles': roles},
            }),
            200,
          );
        }),
      );

      final result = await AuthService.login(
        email: 'wrong-role@example.com',
        password: 'password',
      );

      expect(result.success, isFalse);
      expect(result.message, 'This account does not have customer access.');
      const storage = FlutterSecureStorage();
      expect(await storage.read(key: 'wasla_auth_token'), isNull);
      expect(await storage.read(key: 'wasla_refresh_token'), isNull);
    }
  });

  test('stored session without customer role is cleared', () async {
    const storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'invalid-access');
    await storage.write(key: 'wasla_refresh_token', value: 'invalid-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['driver']}),
    );

    expect(await AuthService.loadSession(), isNull);
    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });

  test('registration persists access and refresh tokens', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/auth/register');
        return http.Response(
          jsonEncode({
            'accessToken': 'access-register',
            'refreshToken': 'refresh-register',
            'expiresIn': 900,
            'user': {
              'id': '13',
              'fullName': 'New Customer',
              'roles': ['customer'],
            },
          }),
          200,
        );
      }),
    );

    final result = await AuthService.register(
      fullName: 'New Customer',
      email: 'new@example.com',
      phone: '+201000000000',
      password: 'Password1',
    );

    expect(result.success, isTrue);
    final storage = const FlutterSecureStorage();
    expect(await storage.read(key: 'wasla_auth_token'), 'access-register');
    expect(await storage.read(key: 'wasla_refresh_token'), 'refresh-register');
  });

  test('email verification sends only the documented code field', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/auth/verify-email');
        expect(jsonDecode(request.body), {
          'email': 'customer@example.com',
          'code': '123456',
        });
        return http.Response(
          jsonEncode({
            'accessToken': 'verified-access',
            'refreshToken': 'verified-refresh',
            'expiresIn': 900,
            'user': {
              'id': '12',
              'fullName': 'Customer',
              'roles': ['customer'],
            },
          }),
          200,
        );
      }),
    );

    final result = await AuthService.verifyEmail(
      email: 'customer@example.com',
      code: '123456',
    );

    expect(result.success, isTrue);
    expect(result.session?.token, 'verified-access');
  });

  test(
    'password reset sends only the documented code and newPassword fields',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.url.path, '/api/auth/reset-password');
          expect(jsonDecode(request.body), {
            'email': 'customer@example.com',
            'code': '654321',
            'newPassword': 'NewPassword1',
          });
          return http.Response('{}', 200);
        }),
      );

      final result = await AuthService.resetPassword(
        email: 'customer@example.com',
        otp: '654321',
        password: 'NewPassword1',
      );

      expect(result.success, isTrue);
    },
  );

  test('refresh rotates tokens and retries the original request', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');
    await storage.write(key: 'wasla_refresh_token', value: 'old-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_token_expiry',
      value: DateTime.now()
          .subtract(const Duration(minutes: 1))
          .millisecondsSinceEpoch
          .toString(),
    );

    var protectedCalls = 0;
    var refreshCalls = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          return http.Response(
            jsonEncode({
              'accessToken': 'new-access',
              'refreshToken': 'new-refresh',
              'expiresIn': 900,
            }),
            200,
          );
        }
        protectedCalls++;
        if (protectedCalls == 1) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired'},
            }),
            401,
          );
        }
        expect(request.headers['Authorization'], 'Bearer new-access');
        return http.Response(jsonEncode({'ok': true}), 200);
      }),
    );

    final result = await AuthService.apiRequest(
      method: 'GET',
      endpoint: '/protected',
    );

    expect(result['ok'], isTrue);
    expect(protectedCalls, 2);
    expect(refreshCalls, 1);
    expect(await storage.read(key: 'wasla_auth_token'), 'new-access');
    expect(await storage.read(key: 'wasla_refresh_token'), 'new-refresh');
  });

  test('simultaneous expired requests share one refresh operation', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');
    await storage.write(key: 'wasla_refresh_token', value: 'old-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );

    var refreshCalls = 0;
    var protectedCalls = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response(
            jsonEncode({
              'accessToken': 'shared-access',
              'refreshToken': 'shared-refresh',
              'expiresIn': 900,
            }),
            200,
          );
        }
        protectedCalls++;
        if (protectedCalls <= 2) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired'},
            }),
            401,
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      }),
    );

    final results = await Future.wait([
      AuthService.apiRequest(method: 'GET', endpoint: '/first'),
      AuthService.apiRequest(method: 'GET', endpoint: '/second'),
    ]);

    expect(results.every((result) => result['ok'] == true), isTrue);
    expect(refreshCalls, 1);
  });

  test('SESSION_ENDED clears the stored session', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');
    await storage.write(key: 'wasla_refresh_token', value: 'old-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          return http.Response(
            jsonEncode({
              'error': {'code': 'SESSION_ENDED', 'message': 'ended'},
            }),
            401,
          );
        }
        return http.Response(
          jsonEncode({
            'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired'},
          }),
          401,
        );
      }),
    );

    await expectLater(
      AuthService.apiRequest(method: 'GET', endpoint: '/protected'),
      throwsA(
        isA<AuthenticatedApiException>().having(
          (error) => error.code,
          'code',
          'SESSION_ENDED',
        ),
      ),
    );

    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });

  test('refresh network failure does not clear a valid session', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');
    await storage.write(key: 'wasla_refresh_token', value: 'old-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/auth/refresh') {
          throw http.ClientException('offline');
        }
        return http.Response(
          jsonEncode({
            'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired'},
          }),
          401,
        );
      }),
    );

    await expectLater(
      AuthService.apiRequest(method: 'GET', endpoint: '/protected'),
      throwsA(isA<AuthenticatedApiException>()),
    );

    expect(await storage.read(key: 'wasla_auth_token'), 'expired-access');
    expect(await storage.read(key: 'wasla_refresh_token'), 'old-refresh');
  });

  test('hasValidSession refreshes an expired session', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');
    await storage.write(key: 'wasla_refresh_token', value: 'old-refresh');
    await storage.write(
      key: 'wasla_user_data',
      value: jsonEncode({'id': '12', 'roles': ['customer']}),
    );
    await storage.write(
      key: 'wasla_token_expiry',
      value: DateTime.now()
          .subtract(const Duration(minutes: 1))
          .millisecondsSinceEpoch
          .toString(),
    );

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/auth/refresh');
        return http.Response(
          jsonEncode({
            'accessToken': 'fresh-access',
            'refreshToken': 'fresh-refresh',
            'expiresIn': 900,
          }),
          200,
        );
      }),
    );

    expect(await AuthService.hasValidSession(), isTrue);
    expect(await storage.read(key: 'wasla_auth_token'), 'fresh-access');
  });

  test('logout sends the refresh token and clears local data', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'access-1');
    await storage.write(key: 'wasla_refresh_token', value: 'refresh-1');

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/auth/logout');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['refreshToken'], 'refresh-1');
        return http.Response('', 204);
      }),
    );

    final result = await AuthService.logout();

    expect(result.success, isTrue);
    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });

  test('logout clears local data when the network request fails', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'access-1');
    await storage.write(key: 'wasla_refresh_token', value: 'refresh-1');

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        throw http.ClientException('offline');
      }),
    );

    await AuthService.logout();

    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });

  test('logout clears local data on a non-2xx server response', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'access-1');
    await storage.write(key: 'wasla_refresh_token', value: 'refresh-1');
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {'code': 'SERVER_ERROR', 'message': 'failed'},
          }),
          500,
        );
      }),
    );

    final result = await AuthService.logout();

    expect(result.success, isFalse);
    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });

  test('logout with no refresh token clears local data', () async {
    const FlutterSecureStorage storage = FlutterSecureStorage();
    await storage.write(key: 'wasla_auth_token', value: 'expired-access');

    final result = await AuthService.logout();

    expect(result.success, isTrue);
    expect(await storage.read(key: 'wasla_auth_token'), isNull);
    expect(await storage.read(key: 'wasla_refresh_token'), isNull);
  });
}
