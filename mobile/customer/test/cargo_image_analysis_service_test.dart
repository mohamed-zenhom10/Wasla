import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/models/shipment.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_image_analysis_service.dart';
import 'package:main/services/cargo_order_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
      'wasla_user_data': jsonEncode({'role': 'customer'}),
    });
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  test(
    'uploads the image with auth and parses estimates for all items',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/ai/cargo/analyze');
          expect(
            request.headers['authorization'],
            'Bearer customer-test-token',
          );
          expect(request.headers['content-type'], 'image/jpeg');
          expect(request.bodyBytes, [1, 2, 3]);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'recommended_vehicle_type_code': 'quarter_truck',
                'products': [
                  {
                    'item_name': 'كنبة',
                    'quantity': 2,
                    'suitable_vehicle_type': 'ربع نقل',
                    'is_disassemblable': true,
                    'dimensions_cm': {'length': 180, 'width': 85, 'height': 75},
                    'disassembled_dimensions_cm': {
                      'length': 90,
                      'width': 85,
                      'height': 40,
                    },
                    'packed_dimensions_cm': {
                      'length': 90,
                      'width': 85,
                      'height': 40,
                    },
                    'packed_space_m3': {'min': 0.28, 'max': 0.36},
                    'dimension_source': 'packaging_or_product_label',
                    'visible_product_reference':
                        'Model ABC; package dimensions 90 × 85 × 40 cm',
                    'packing_note': 'فك الأرجل ورص القطع المسطحة بجانب بعضها',
                    'estimated_weight_kg': {'min': 35, 'max': 55},
                    'material': 'قماش وخشب',
                    'confidence': 0.82,
                  },
                  {
                    'item_name': 'صندوق',
                    'quantity': 1,
                    'suitable_vehicle_type': 'ربع نقل',
                    'is_disassemblable': false,
                    'dimensions_cm': {
                      'length': 40,
                      'width': 30,
                      'height': null,
                    },
                    'disassembled_dimensions_cm': {
                      'length': null,
                      'width': null,
                      'height': null,
                    },
                    'packed_dimensions_cm': {
                      'length': 40,
                      'width': 30,
                      'height': 25,
                    },
                    'packed_space_m3': {'min': 0.03, 'max': 0.05},
                    'dimension_source': 'visual_estimate',
                    'visible_product_reference': '',
                    'packing_note': 'يوضع الصندوق بشكل مستقيم',
                    'estimated_weight_kg': {'min': 3, 'max': 5},
                    'material': 'كرتون',
                    'confidence': 0.7,
                  },
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final analysis = await CargoImageAnalysisService().analyze(
        imageBytes: [1, 2, 3],
        contentType: 'image/jpeg',
      );

      expect(analysis.products, hasLength(2));
      expect(analysis.recommendedVehicleTypeCode, 'quarter_truck');
      expect(analysis.products.first.dimensionsLabel, '180 × 85 × 75');
      expect(analysis.products.first.isDisassemblable, isTrue);
      expect(
        analysis.products.first.disassembledDimensionsLabel,
        '90 × 85 × 40',
      );
      expect(analysis.products.first.packedDimensionsLabel, '90 × 85 × 40');
      expect(analysis.products.first.packedSpaceLabel, '0.28–0.36');
      expect(analysis.totalPackedSpaceMinM3, closeTo(0.59, 0.00001));
      expect(analysis.totalPackedSpaceMaxM3, closeTo(0.77, 0.00001));
      expect(
        analysis.products.first.visibleProductReference,
        contains('Model ABC'),
      );
      expect(analysis.products.first.weightLabel, '35–55');
      expect(analysis.products.first.confidence, 0.82);
      expect(
        (analysis.products.first.maxWeightKg! *
                analysis.products.first.quantity) +
            analysis.products.last.maxWeightKg!,
        115,
      );
    },
  );

  test('uses the Gemini API directly for local debug analysis', () async {
    final service = CargoImageAnalysisService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.host, 'generativelanguage.googleapis.com');
        expect(request.url.path, contains(':generateContent'));
        expect(request.url.queryParameters['key'], 'local-test-key');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final parts =
            ((body['contents'] as List).first as Map<String, dynamic>)['parts']
                as List;
        final image =
            (parts[1] as Map<String, dynamic>)['inline_data']
                as Map<String, dynamic>;
        expect(image['mime_type'], 'image/jpeg');
        expect(image['data'], 'AQID');

        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'recommended_vehicle_type_code': 'small_pickup',
                          'products': [
                            {
                              'item_name': 'كرسي',
                              'quantity': 1,
                              'suitable_vehicle_type': 'ربع نقل',
                              'is_disassemblable': true,
                              'dimensions_cm': {
                                'length': 50,
                                'width': 45,
                                'height': 90,
                              },
                              'disassembled_dimensions_cm': {
                                'length': 50,
                                'width': 45,
                                'height': 15,
                              },
                              'packed_dimensions_cm': {
                                'length': 50,
                                'width': 45,
                                'height': 15,
                              },
                              'packed_space_m3': {'min': 0.03, 'max': 0.05},
                              'dimension_source': 'visual_estimate',
                              'visible_product_reference': '',
                              'packing_note':
                                  'تفكيك الأرجل ثم رصها بجانب المقعد',
                              'estimated_weight_kg': {'min': 5, 'max': 8},
                              'material': 'خشب',
                              'confidence': 0.8,
                            },
                          ],
                        }),
                      },
                    ],
                  },
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final analysis = await service.analyze(
      imageBytes: [1, 2, 3],
      contentType: 'image/jpeg',
      geminiApiKey: 'local-test-key',
    );

    expect(analysis.products, hasLength(1));
    expect(analysis.recommendedVehicleTypeCode, 'small_pickup');
    expect(analysis.products.single.name, 'كرسي');
    expect(analysis.products.single.dimensionsLabel, '50 × 45 × 90');
    expect(analysis.products.single.isDisassemblable, isTrue);
    expect(
      analysis.products.single.disassembledDimensionsLabel,
      '50 × 45 × 15',
    );
    expect(analysis.products.single.packedSpaceLabel, '0.03–0.05');
    expect(analysis.products.single.weightLabel, '5–8');
  });

  test('rejects malformed analysis responses', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'products': [{}],
          }),
          200,
        ),
      ),
    );

    await expectLater(
      CargoImageAnalysisService().analyze(
        imageBytes: [1],
        contentType: 'image/png',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('applies estimates to the draft and can restore prior form values', () {
    final draft = CargoOrderDraft()
      ..cargoDescription = 'Moving my sofa'
      ..weightKg = 20;
    final products = [
      const CargoAiProduct(
        name: 'Sofa',
        quantity: 1,
        vehicleType: 'Quarter truck',
        isDisassemblable: true,
        lengthCm: 180,
        widthCm: 85,
        heightCm: 75,
        disassembledLengthCm: 90,
        disassembledWidthCm: 85,
        disassembledHeightCm: 40,
        packedLengthCm: 90,
        packedWidthCm: 85,
        packedHeightCm: 40,
        packedSpaceMinM3: 0.28,
        packedSpaceMaxM3: 0.36,
        dimensionSource: 'packaging_or_product_label',
        visibleProductReference: 'Model ABC',
        packingNote: 'فك الأرجل ورص القطع المسطحة',
        minWeightKg: 35,
        maxWeightKg: 55,
        material: 'Fabric',
        confidence: 0.8,
      ),
    ];

    draft.catalog = const ShipmentCatalog(
      categories: [],
      vehicleTypes: [
        ShipmentVehicleType(
          id: '2',
          nameEn: 'Quarter Truck',
          code: 'quarter_truck',
        ),
      ],
      minScheduleLeadMinutes: 30,
    );
    draft.applyAiAnalysis(
      CargoAiAnalysis(
        products: products,
        recommendedVehicleTypeCode: 'quarter_truck',
      ),
    );

    expect(draft.weightKg, 55);
    expect(draft.cargoDescription, contains('Moving my sofa'));
    expect(
      draft.cargoDescription,
      contains('AI detected cargo: Sofa × 1 (قابلة للفك'),
    );
    expect(
      draft.cargoDimensionsText,
      'Sofa × 1: أبعادها وهي مجمعة 180 × 85 × 75 سم؛ أكبر قطعة بعد الفك '
      '90 × 85 × 40 سم؛ بعد الرص 90 × 85 × 40 سم، مساحة 0.28–0.36 م³ '
      'للقطعة. فك الأرجل ورص القطع المسطحة. النص الظاهر: Model ABC. '
      'المصدر: بيانات العبوة أو مواصفات المنتج.',
    );
    expect(draft.aiRecommendedVehicleTypeId, '2');
    expect(draft.aiRecommendedVehicleTypeName, 'Quarter Truck');
    expect(
      draft.descriptionForShipment,
      contains('Cargo dimensions (visual estimate, cm; L × W × H)'),
    );
    expect(draft.descriptionForShipment, contains('Model ABC'));
    expect(draft.descriptionForShipment, contains('مساحة 0.28–0.36 م³'));
    expect(draft.aiProducts, products);

    draft.clearAiEstimate();

    expect(draft.weightKg, 20);
    expect(draft.cargoDescription, 'Moving my sofa');
    expect(draft.cargoDimensionsText, isEmpty);
    expect(draft.aiProducts, isEmpty);
    expect(draft.aiRecommendedVehicleTypeCode, isNull);
  });
}
