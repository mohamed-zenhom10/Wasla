import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:main/components/auth_components.dart';
import 'package:main/models/policy.dart';
import 'package:main/pages/auth/login_screen.dart';
import 'package:main/pages/auth/policy_screen.dart';
import 'package:main/pages/auth/policy_viewer_screen.dart';
import 'package:main/pages/auth/sign_up_screen.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/screens/splash_screen.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/policies_service.dart';

void main() {
  final samplePoliciesJson = {
    'policies': [
      {
        'type': 'terms',
        'version': '1.0.0',
        'contentEn': 'Terms and Conditions English Content',
        'contentAr': 'الشروط والأحكام بالعربية',
        'publishedAt': '2026-01-01T00:00:00.000Z',
        'requiresAcceptance': true,
      },
      {
        'type': 'privacy',
        'version': '1.2.0',
        'contentEn': 'Privacy Policy English Content',
        'contentAr': 'سياسة الخصوصية بالعربية',
        'publishedAt': '2026-02-01T00:00:00.000Z',
        'requiresAcceptance': true,
      },
      {
        'type': 'safety',
        'version': '2.0.0',
        'contentEn': 'Safety Policy English Content',
        'contentAr': null,
        'publishedAt': '2026-03-01T00:00:00.000Z',
        'requiresAcceptance': false,
      },
    ],
    'requiresAcceptance': true,
  };

  http.Response jsonResponse(Map<String, dynamic> body, [int status = 200]) {
    return http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'test-token',
      'wasla_refresh_token': 'test-refresh',
      'wasla_user_data': jsonEncode({
        'id': 'user_1',
        'roles': ['customer'],
      }),
    });
    AuthService.clearSessionExpiredRedirect();
    AuthService.replaceHttpClientForTesting(http.Client());
    LanguageService.current = 'en';
  });

  group('1. Policy & PoliciesResponse Models', () {
    test('parses Policy json correctly', () {
      final json = {
        'type': 'terms',
        'version': '1.0.0',
        'contentEn': 'English text',
        'contentAr': 'النص العربي',
        'publishedAt': '2026-01-01T00:00:00.000Z',
        'requiresAcceptance': true,
      };

      final policy = Policy.fromJson(json);

      expect(policy.type, 'terms');
      expect(policy.version, '1.0.0');
      expect(policy.contentEn, 'English text');
      expect(policy.contentAr, 'النص العربي');
      expect(policy.publishedAt, DateTime.parse('2026-01-01T00:00:00.000Z'));
      expect(policy.requiresAcceptance, isTrue);
      expect(policy.hasArabicContent, isTrue);
    });

    test('parses PoliciesResponse json correctly', () {
      final response = PoliciesResponse.fromJson(samplePoliciesJson);

      expect(response.policies.length, 3);
      expect(response.requiresAcceptance, isTrue);

      final terms = response.getByType('terms');
      expect(terms, isNotNull);
      expect(terms?.version, '1.0.0');

      final privacy = response.getByType('privacy');
      expect(privacy, isNotNull);
      expect(privacy?.version, '1.2.0');

      final nonexistent = response.getByType('nonexistent');
      expect(nonexistent, isNull);
    });

    test('rejects malformed PoliciesResponse json', () {
      expect(
        () => PoliciesResponse.fromJson({'requiresAcceptance': true}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('2. Language-aware Content Resolution', () {
    test('returns Arabic content when language is ar and contentAr is present', () {
      final policy = Policy.fromJson({
        'type': 'terms',
        'version': '1.0',
        'contentEn': 'English',
        'contentAr': 'عربي',
        'publishedAt': '2026-01-01T00:00:00.000Z',
      });

      expect(policy.getContent('ar'), 'عربي');
    });

    test('falls back to English content when language is ar but contentAr is null/empty', () {
      final policy = Policy.fromJson({
        'type': 'safety',
        'version': '1.0',
        'contentEn': 'English Safety',
        'contentAr': null,
        'publishedAt': '2026-01-01T00:00:00.000Z',
      });

      expect(policy.getContent('ar'), 'English Safety');

      final policyEmptyAr = Policy.fromJson({
        'type': 'safety',
        'version': '1.0',
        'contentEn': 'English Safety',
        'contentAr': '',
        'publishedAt': '2026-01-01T00:00:00.000Z',
      });

      expect(policyEmptyAr.getContent('ar'), 'English Safety');
    });

    test('returns English content when language is en', () {
      final policy = Policy.fromJson({
        'type': 'terms',
        'version': '1.0',
        'contentEn': 'English Terms',
        'contentAr': 'الشروط',
        'publishedAt': '2026-01-01T00:00:00.000Z',
      });

      expect(policy.getContent('en'), 'English Terms');
    });
  });

  group('3. PoliciesService API Integration', () {
    test('getPolicies fetches public GET /policies endpoint', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/policies')) {
            return jsonResponse(samplePoliciesJson);
          }
          return http.Response('{}', 404);
        }),
      );

      final service = PoliciesService();
      final response = await service.getPolicies();

      expect(response.policies.length, 3);
      expect(response.policies.first.type, 'terms');
    });

    test('getMe fetches GET /me and returns needsPolicyAcceptance', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/me')) {
            return jsonResponse({
              'id': 'user_1',
              'name': 'Test User',
              'needsPolicyAcceptance': true,
            });
          }
          return http.Response('{}', 404);
        }),
      );

      final service = PoliciesService();
      final me = await service.getMe();

      expect(me['needsPolicyAcceptance'], isTrue);
    });

    test('acceptPolicies posts to POST /me/accept-policies', () async {
      bool acceptCalled = false;
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/me/accept-policies') &&
              request.method == 'POST') {
            acceptCalled = true;
            return jsonResponse({
              'id': 'user_1',
              'needsPolicyAcceptance': false,
            });
          }
          return http.Response('{}', 404);
        }),
      );

      final service = PoliciesService();
      final result = await service.acceptPolicies();

      expect(acceptCalled, isTrue);
      expect(result['needsPolicyAcceptance'], isFalse);
    });

    test('policy verification allows no pending action', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/me')) {
            return jsonResponse({
              'user': {
                'id': 'user_1',
                'roles': ['customer'],
                'needsPolicyAcceptance': false,
              },
            });
          }
          return jsonResponse({}, 404);
        }),
      );

      final result =
          await PoliciesService().verifyCurrentUserPolicies();

      expect(result.needsAcceptance, isFalse);
      expect(result.policies, isNull);
    });

    test('policy verification rejects malformed policy status', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          return jsonResponse({'id': 'user_1'});
        }),
      );

      expect(
        PoliciesService().verifyCurrentUserPolicies(),
        throwsA(
          isA<PoliciesApiException>().having(
            (error) => error.code,
            'code',
            'MALFORMED_RESPONSE',
          ),
        ),
      );
    });

    test('policy verification reports network failures', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          throw http.ClientException('offline');
        }),
      );

      expect(
        PoliciesService().verifyCurrentUserPolicies(),
        throwsA(
          isA<PoliciesApiException>().having(
            (error) => error.code,
            'code',
            'NETWORK_ERROR',
          ),
        ),
      );
    });

    test('policy verification identifies unauthorized sessions', () async {
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          return jsonResponse({
            'error': {
              'code': 'SESSION_ENDED',
              'message': 'Session ended',
            },
          }, 401);
        }),
      );

      try {
        await PoliciesService().verifyCurrentUserPolicies();
        fail('Expected policy verification to fail');
      } on PoliciesApiException catch (error) {
        expect(PoliciesService().isUnauthorized(error), isTrue);
      }
    });
  });

  group('4. Policy Widgets & UI Flow', () {
    testWidgets('PolicyScreen renders title and scrollable policy content', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final policy = Policy.fromJson({
        'type': 'terms',
        'version': '1.0.0',
        'contentEn': 'Detailed Terms & Conditions text line 1\nLine 2',
        'publishedAt': '2026-01-01T00:00:00.000Z',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: PolicyScreen(policy: policy),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Terms & Conditions'), findsOneWidget);
      expect(
        find.textContaining('Detailed Terms & Conditions text line 1'),
        findsOneWidget,
      );
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });

    testWidgets('PoliciesListScreen shows policy list with versions and dates', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final policies = [
        Policy.fromJson({
          'type': 'terms',
          'version': '1.0.0',
          'contentEn': 'Terms content',
          'publishedAt': '2026-01-01T00:00:00.000Z',
        }),
        Policy.fromJson({
          'type': 'privacy',
          'version': '2.1.0',
          'contentEn': 'Privacy content',
          'publishedAt': '2026-02-15T00:00:00.000Z',
        }),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: PoliciesListScreen(policies: policies),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Terms & Conditions'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.textContaining('Version 1.0.0'), findsOneWidget);
      expect(find.textContaining('Version 2.1.0'), findsOneWidget);
    });

    testWidgets('EmptyPoliciesScreen renders empty state with retry button', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool retryPressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: EmptyPoliciesScreen(
            onRetry: () => retryPressed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No policies available at this time'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      expect(retryPressed, isTrue);
    });

    testWidgets('SignUpScreen checkbox prevents submit when unchecked', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: SignUpScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Continue without checking terms
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(
        find.text('Please accept the Terms and Privacy Policy.'),
        findsOneWidget,
      );
    });

    testWidgets('SignUpScreen Terms opens policy viewer', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/policies')) {
            return jsonResponse(samplePoliciesJson);
          }
          return http.Response('{}', 404);
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: SignUpScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final termsLink = find.text('Terms');
      expect(termsLink, findsOneWidget);

      await tester.tap(termsLink, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(PolicyViewerScreen), findsOneWidget);
      expect(find.text('Terms & Conditions'), findsOneWidget);
    });

    testWidgets('SignUpScreen Privacy opens policy viewer', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path.endsWith('/policies')) {
            return jsonResponse(samplePoliciesJson);
          }
          return http.Response('{}', 404);
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: SignUpScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final privacyLink = find.text('Privacy');
      expect(privacyLink, findsOneWidget);

      await tester.tap(privacyLink, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(PolicyViewerScreen), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
    });

    testWidgets(
      'Login flow checks needsPolicyAcceptance and navigates to PoliciesListScreen if true',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        AuthService.replaceHttpClientForTesting(
          http_testing.MockClient((request) async {
            if (request.url.path.endsWith('/auth/login')) {
              return jsonResponse({
                'token': 'mock-token',
                'user': {
                  'id': 'user_1',
                  'name': 'Test User',
                  'roles': ['customer'],
                },
              });
            }
            if (request.url.path.endsWith('/me/device-token')) {
              return jsonResponse({'success': true});
            }
            if (request.url.path.endsWith('/me')) {
              return jsonResponse({'id': 'user_1', 'needsPolicyAcceptance': true});
            }
            if (request.url.path.endsWith('/policies')) {
              return jsonResponse(samplePoliciesJson);
            }
            return jsonResponse({});
          }),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: LoginScreen(),
          ),
        );
        await tester.pumpAndSettle();

        // Enter email and password into LabeledInput fields
        final emailInput = find.descendant(
          of: find.widgetWithText(LabeledInput, 'Email'),
          matching: find.byType(TextField),
        );
        final passwordInput = find.descendant(
          of: find.widgetWithText(LabeledInput, 'Password'),
          matching: find.byType(TextField),
        );

        await tester.enterText(emailInput, 'test@example.com');
        await tester.enterText(passwordInput, 'Password123');

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        // Verify navigated to PoliciesListScreen because needsPolicyAcceptance is true
        expect(find.byType(PoliciesListScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
      },
    );

    testWidgets(
      'Login flow navigates directly to HomeScreen if needsPolicyAcceptance is false',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        AuthService.replaceHttpClientForTesting(
          http_testing.MockClient((request) async {
            if (request.url.path.endsWith('/auth/login')) {
              return jsonResponse({
                'token': 'mock-token',
                'user': {
                  'id': 'user_1',
                  'name': 'Test User',
                  'roles': ['customer'],
                },
              });
            }
            if (request.url.path.endsWith('/me/device-token')) {
              return jsonResponse({'success': true});
            }
            if (request.url.path.endsWith('/me')) {
              return jsonResponse({'id': 'user_1', 'needsPolicyAcceptance': false});
            }
            if (request.url.path.endsWith('/me/notifications/unread-count')) {
              return jsonResponse({'count': 0});
            }
            if (request.url.path.endsWith('/me/wallet')) {
              return jsonResponse({
                'wallet': {'balance': '100.00', 'available': '100.00'},
              });
            }
            if (request.url.path.endsWith('/me/shipments')) {
              return jsonResponse({'shipments': [], 'page': 1, 'hasMore': false});
            }
            if (request.url.path.endsWith('/catalog')) {
              return jsonResponse({'categories': []});
            }
            return jsonResponse({});
          }),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: LoginScreen(),
          ),
        );
        await tester.pumpAndSettle();

        final emailInput = find.descendant(
          of: find.widgetWithText(LabeledInput, 'Email'),
          matching: find.byType(TextField),
        );
        final passwordInput = find.descendant(
          of: find.widgetWithText(LabeledInput, 'Password'),
          matching: find.byType(TextField),
        );

        await tester.enterText(emailInput, 'test@example.com');
        await tester.enterText(passwordInput, 'Password123');

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        // Verify navigated directly to HomeScreen
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'SplashScreen redirects to PoliciesListScreen when logged in user needs policy acceptance',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        AuthService.replaceHttpClientForTesting(
          http_testing.MockClient((request) async {
            if (request.url.path.endsWith('/me')) {
              return jsonResponse({'id': 'user_1', 'needsPolicyAcceptance': true});
            }
            if (request.url.path.endsWith('/policies')) {
              return jsonResponse(samplePoliciesJson);
            }
            return jsonResponse({});
          }),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: SplashScreen(),
          ),
        );

        // Wait for splash timer (2s)
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 5));

        expect(find.byType(PoliciesListScreen), findsOneWidget);
      },
    );
  });
}