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
      throwsA(isA<CargoAnalysisException>()),
    );
  });

  test('rejects image larger than 5MB', () async {
    final largeImage = List<int>.filled(6 * 1024 * 1024, 1);
    await expectLater(
      CargoImageAnalysisService().analyze(
        imageBytes: largeImage,
        contentType: 'image/jpeg',
      ),
      throwsA(
        isA<CargoAnalysisException>().having(
          (e) => e.code,
          'code',
          'IMAGE_TOO_LARGE',
        ),
      ),
    );
  });

  test('rejects invalid content type', () async {
    await expectLater(
      CargoImageAnalysisService().analyze(
        imageBytes: [1, 2, 3],
        contentType: 'application/pdf',
      ),
      throwsA(
        isA<CargoAnalysisException>().having(
          (e) => e.code,
          'code',
          'INVALID_CONTENT_TYPE',
        ),
      ),
    );
  });

  test(
    'rejects empty bytes and image formats not accepted by the AI API',
    () async {
      var requests = 0;
      AuthService.replaceHttpClientForTesting(
        MockClient((_) async {
          requests++;
          return http.Response('{}', 200);
        }),
      );
      final service = CargoImageAnalysisService();

      await expectLater(
        service.analyze(imageBytes: [], contentType: 'image/jpeg'),
        throwsA(
          isA<CargoAnalysisException>().having(
            (error) => error.code,
            'code',
            'INVALID_IMAGE',
          ),
        ),
      );
      await expectLater(
        service.analyze(imageBytes: [1], contentType: 'image/gif'),
        throwsA(
          isA<CargoAnalysisException>().having(
            (error) => error.code,
            'code',
            'INVALID_CONTENT_TYPE',
          ),
        ),
      );
      expect(requests, 0);
    },
  );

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

  const catalog = ShipmentCatalog(
    categories: [
      ShipmentCargoCategory(id: '1', code: 'furniture', nameEn: 'Furniture'),
      ShipmentCargoCategory(id: '2', code: 'appliances', nameEn: 'Appliances'),
    ],
    vehicleTypes: [],
    minScheduleLeadMinutes: 30,
  );
  final product = {
    'item_name': 'ثلاجة',
    'quantity': 1,
    'suitable_vehicle_type': 'ربع نقل',
    'is_disassemblable': false,
    'dimensions_cm': {'length': 70, 'width': 70, 'height': 170},
    'disassembled_dimensions_cm': {
      'length': null,
      'width': null,
      'height': null,
    },
    'packed_dimensions_cm': {'length': 70, 'width': 70, 'height': 170},
    'packed_space_m3': {'min': 0.8, 'max': 0.9},
    'dimension_source': 'visual_estimate',
    'visible_product_reference': '',
    'packing_note': '',
    'estimated_weight_kg': {'min': 60, 'max': 80},
    'material': 'معدن',
    'confidence': 0.9,
  };

  test('with a Gemini key, one request returns estimates and category', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      expect(request.url.host, 'generativelanguage.googleapis.com');
      expect(request.url.query, isEmpty);
      expect(request.headers['x-goog-api-key'], 'test-key');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final schema = body['generationConfig']['responseSchema'];
      expect(
        schema['properties']['recommended_cargo_category_code']['enum'],
        ['furniture', 'appliances'],
      );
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
                        'recommended_cargo_category_code': 'appliances',
                        'products': [product],
                      }),
                    },
                  ],
                },
              },
            ],
          }),
        ),
        200,
      );
    });

    final analysis =
        await CargoImageAnalysisService(
          client: client,
          geminiApiKey: 'test-key',
        ).analyze(
          imageBytes: [1, 2, 3],
          contentType: 'image/jpeg',
          categories: catalog.activeCategories,
        );

    expect(requests, 1);
    expect(analysis.recommendedCargoCategoryCode, 'appliances');
    expect(analysis.products.single.name, 'ثلاجة');
  });

  test('reports a rejected Gemini key', () async {
    await expectLater(
      CargoImageAnalysisService(
        client: MockClient((_) async => http.Response('{}', 403)),
        geminiApiKey: 'bad-key',
      ).analyze(imageBytes: [1], contentType: 'image/jpeg'),
      throwsA(
        isA<CargoAnalysisException>().having(
          (error) => error.code,
          'code',
          'AI_PROVIDER_ERROR',
        ),
      ),
    );
  });

  test('AI category fills an empty choice but never replaces one', () {
    CargoAiAnalysis analysis(String? code) => CargoAiAnalysis(
      products: [CargoAiProduct.fromJson(product)],
      recommendedVehicleTypeCode: 'small_pickup',
      recommendedCargoCategoryCode: code,
    );

    final draft = CargoOrderDraft()..catalog = catalog;
    draft.applyAiAnalysis(analysis('appliances'));
    expect(draft.categoryId, '2');
    expect(draft.category, 'Appliances');
    draft.clearAiEstimate(clearCategory: true);
    expect(draft.categoryId, isNull);

    draft.applyAiAnalysis(analysis('not_in_catalog'));
    expect(draft.categoryId, isNull);
    draft.applyAiAnalysis(analysis(null));
    expect(draft.categoryId, isNull);

    draft
      ..categoryId = '1'
      ..category = 'Furniture';
    draft.applyAiAnalysis(analysis('appliances'));
    expect(draft.categoryId, '1');
    draft.clearAiEstimate();
    expect(draft.categoryId, '1');
  });
}
