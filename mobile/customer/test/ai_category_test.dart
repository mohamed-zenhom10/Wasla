import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/capture_cargo_page.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('AI estimate selects the category and stays on the AI step', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
      'wasla_user_data': jsonEncode({'role': 'customer'}),
    });
    addTearDown(() => AuthService.replaceHttpClientForTesting(http.Client()));
    var analyses = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/catalog') {
          return _json({
            'cargoCategories': [
              {'id': '1', 'code': 'furniture', 'nameEn': 'Furniture'},
              {'id': '2', 'code': 'appliances', 'nameEn': 'Appliances'},
            ],
            'vehicleTypes': [],
            'settings': {'minScheduleLeadMinutes': 30},
          });
        }
        expect(request.url.path, '/api/ai/cargo/analyze');
        analyses++;
        const unknown = {'length': null, 'width': null, 'height': null};
        return _json({
          'recommended_vehicle_type_code': 'small_pickup',
          'recommended_cargo_category_code': 'appliances',
          'products': [
            {
              'item_name': 'Fridge',
              'quantity': 1,
              'suitable_vehicle_type': 'small',
              'is_disassemblable': false,
              'dimensions_cm': unknown,
              'disassembled_dimensions_cm': unknown,
              'packed_dimensions_cm': unknown,
              'packed_space_m3': {'min': null, 'max': null},
              'dimension_source': 'unknown',
              'visible_product_reference': '',
              'packing_note': '',
              'estimated_weight_kg': {'min': 60, 'max': 80},
              'material': 'metal',
              'confidence': 0.9,
            },
          ],
        });
      }),
    );

    // No catalog yet, so the page has to load it to resolve the category.
    final draft = CargoOrderDraft()
      ..useAiEstimate = true
      ..photos.add(
        CargoPhotoDraft(
          bytes: base64Decode(
            'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
          ),
          contentType: 'image/jpeg',
          fileName: 'fridge.jpg',
        ),
      );
    await tester.pumpWidget(MaterialApp(home: CaptureCargoPage(draft: draft)));
    await tester.tap(find.text('Analyze cargo photo'));
    await tester.pumpAndSettle();

    expect(analyses, 1);
    expect(draft.categoryId, '2');
    expect(find.text('Category: Appliances'), findsOneWidget);
    expect(find.text('Estimate your cargo'), findsOneWidget);

    await tester.tap(find.text('Continue to cargo details'));
    await tester.pumpAndSettle();
    expect(find.text('What are you moving?'), findsOneWidget);
    final next = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Continue'),
    );
    expect(next.onPressed, isNotNull);
  });
}
