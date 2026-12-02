import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';

class CargoImageAnalysisService {
  CargoImageAnalysisService({http.Client? client})
    : _client = client ?? http.Client();

  static const _geminiModel = 'gemini-3.5-flash-lite';
  static const _requestTimeout = Duration(seconds: 90);
  static const _vehicleTypeCodes = [
    'small_pickup',
    'quarter_truck',
    'jumbo',
    'heavy_truck',
  ];

  final http.Client _client;

  Future<CargoAiAnalysis> analyze({
    required List<int> imageBytes,
    required String contentType,
    String? geminiApiKey,
  }) async {
    final response = geminiApiKey == null
        ? await AuthService.apiRequest(
            method: 'POST',
            endpoint: '/ai/cargo/analyze',
            bytes: imageBytes,
            contentType: contentType,
            timeout: const Duration(seconds: 95),
          )
        : await _analyzeWithGemini(
            imageBytes: imageBytes,
            contentType: contentType,
            apiKey: geminiApiKey,
          );
    final rawProducts = response['products'];
    if (rawProducts is! List) {
      throw const FormatException(
        'Image analysis response is missing products.',
      );
    }
    if (rawProducts.any((product) => product is! Map)) {
      throw const FormatException(
        'Image analysis contains an invalid cargo item.',
      );
    }
    final products = rawProducts
        .map(
          (product) => CargoAiProduct.fromJson(
            Map<String, dynamic>.from(product as Map),
          ),
        )
        .toList(growable: false);
    if (products.isEmpty) {
      throw const FormatException(
        'No cargo items were detected in this image.',
      );
    }
    final recommendedVehicleTypeCode =
        response['recommended_vehicle_type_code'];
    if (recommendedVehicleTypeCode is! String ||
        !_vehicleTypeCodes.contains(recommendedVehicleTypeCode)) {
      throw const FormatException(
        'Image analysis response is missing a valid recommended vehicle.',
      );
    }
    return CargoAiAnalysis(
      products: products,
      recommendedVehicleTypeCode: recommendedVehicleTypeCode,
    );
  }

  Future<Map<String, dynamic>> _analyzeWithGemini({
    required List<int> imageBytes,
    required String contentType,
    required String apiKey,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw ArgumentError.value(apiKey, 'apiKey', 'Must not be empty.');
    }

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$_geminiModel:generateContent',
      {'key': trimmedKey},
    );
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': _prompt},
                    {
                      'inline_data': {
                        'mime_type': contentType,
                        'data': base64Encode(imageBytes),
                      },
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0.2,
                'maxOutputTokens': 8192,
                'responseMimeType': 'application/json',
                'responseSchema': _responseSchema,
              },
            }),
          )
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw StateError('Gemini image analysis timed out. Please try again.');
    } on http.ClientException {
      throw StateError(
        'Could not reach Gemini. Check the connection and API key.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Gemini image analysis failed (HTTP ${response.statusCode}). '
        'Check the API key and access to the selected model.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const FormatException('Gemini returned invalid JSON.');
    }
    if (decoded is! Map) {
      throw const FormatException('Gemini returned an invalid response.');
    }
    final candidates = decoded['candidates'];
    final parts = candidates is List && candidates.isNotEmpty
        ? (candidates.first is Map
              ? (candidates.first as Map)['content']
              : null)
        : null;
    final responseParts = parts is Map ? parts['parts'] : null;
    final text = responseParts is List
        ? responseParts
              .whereType<Map>()
              .map((part) => part['text'])
              .whereType<String>()
              .join()
        : '';
    final Object? result;
    try {
      result = jsonDecode(text);
    } on FormatException {
      throw const FormatException(
        'Gemini did not return valid cargo analysis JSON.',
      );
    }
    if (result is! Map) {
      throw const FormatException('Gemini returned an invalid cargo result.');
    }
    return Map<String, dynamic>.from(result);
  }
}

const _prompt = '''
حلل صورة الشحنة واكتشف العناصر الظاهرة التي يمكن نقلها.
- أرجع كل عنصر مختلف مرة واحدة، واستخدم quantity للعناصر المتشابهة.
- لا تخترع عناصر أو أبعاداً؛ استخدم null للقيم التي لا يمكن تقديرها.
- اكتب أسماء العناصر والخامة بالعربية.
- افحص النصوص والأرقام الظاهرة على العبوة أو ملصق المنتج: اسم الموديل والمقاسات. انقل الأرقام المقروءة بدقة، وحوّل البوصة إلى سم عند الحاجة. ميّز بين مقاس المنتج ومقاس صندوق التعبئة، ولا تدّعِ البحث في الإنترنت أو معرفة مواصفات غير ظاهرة.
- قدّر لكل عنصر أبعاده الحالية بالسنتيمتر ووزنه الأدنى والأعلى بالكيلوجرام.
- حدّد is_disassemblable بقيمة true فقط إذا كانت طريقة الفك واضحة من الصورة، وfalse إذا كان العنصر غير قابل للفك بوضوح، واستخدم null عند الشك.
- إذا كان قابلاً للفك، قدّر في disassembled_dimensions_cm أبعاد أكبر قطعة منفردة بعد الفك، وليس حجم الحمولة كلها. لا تخترع أبعاداً؛ استخدم null للأبعاد غير المعروفة.
- قدّر packed_dimensions_cm كصندوق افتراضي يشمل القطعة أو كل أجزاء المنتج بعد فكها ورصها داخل سيارة بطريقة عملية؛ اسمح بتدوير القطع وتكديس المسطح منها، واحسب الفراغات المعقولة. لا تجمع الأطوال حسابياً ولا تجعل الصندوق أصغر من أكبر قطعة.
- packed_space_m3 هو مدى حجم المساحة التي يشغلها عنصر واحد بعد الرص، شامل الفراغات بين القطع. اكتب min وmax منطقيين؛ quantity تستخدم لحساب المساحة الكلية.
- اكتب packing_note بالعربية لشرح طريقة الرص والافتراضات. dimension_source يكون packaging_or_product_label إذا كانت المقاسات الأساسية مقروءة على العبوة/المنتج، visual_estimate إذا كان بصرياً فقط، mixed إذا استخدمت المقاسات المقروءة مع تقدير بصري للرص، وunknown إذا تعذر التقدير. انسخ نص الموديل أو المقاسات المقروءة في visible_product_reference، وإلا اتركه فارغاً.
- اختر نوعاً واحداً للشحنة كلها في recommended_vehicle_type_code، بناءً على مجموع الأوزان والحجم والأبعاد بعد الفك عند توفرها. اختر أصغر مركبة تستوعب الشحنة بأمان:
  small_pickup (بيك أب صغير: 1000 كجم، 4 م³، صندوق 1.8×1.4×1.2 م)
  quarter_truck (ربع نقل: 1500 كجم، 6 م³، صندوق 2.5×1.6×1.5 م)
  jumbo (جامبو: 4000 كجم، 18 م³، صندوق 4.2×2×2 م)
  heavy_truck (نقل تقيل: 10000 كجم، 40 م³، صندوق 6.5×2.4×2.4 م).
- استخدم الحد الأعلى من الوزن والمساحة عند اختيار المركبة، واترك هامشاً واقعياً لفراغات التحميل. لا تختر مركبة أصغر إذا لم تتسع أبعاد الصندوق للحمولة المكدسة.
- suitable_vehicle_type لكل عنصر يكون اسماً عربياً من القائمة: بيك أب صغير، ربع نقل، جامبو، نقل تقيل.
- confidence رقم من 0 إلى 1، والتقديرات البصرية غير مؤكدة.
- أرجع JSON فقط وفق المخطط المحدد.
''';

const _responseSchema = {
  'type': 'OBJECT',
  'properties': {
    'recommended_vehicle_type_code': {
      'type': 'STRING',
      'enum': ['small_pickup', 'quarter_truck', 'jumbo', 'heavy_truck'],
    },
    'products': {
      'type': 'ARRAY',
      'items': {
        'type': 'OBJECT',
        'properties': {
          'item_name': {'type': 'STRING'},
          'quantity': {'type': 'INTEGER'},
          'suitable_vehicle_type': {
            'type': 'STRING',
            'enum': ['بيك أب صغير', 'ربع نقل', 'جامبو', 'نقل تقيل'],
          },
          'is_disassemblable': {'type': 'BOOLEAN', 'nullable': true},
          'dimensions_cm': {
            'type': 'OBJECT',
            'properties': {
              'length': {'type': 'NUMBER', 'nullable': true},
              'width': {'type': 'NUMBER', 'nullable': true},
              'height': {'type': 'NUMBER', 'nullable': true},
            },
            'required': ['length', 'width', 'height'],
          },
          'disassembled_dimensions_cm': {
            'type': 'OBJECT',
            'properties': {
              'length': {'type': 'NUMBER', 'nullable': true},
              'width': {'type': 'NUMBER', 'nullable': true},
              'height': {'type': 'NUMBER', 'nullable': true},
            },
            'required': ['length', 'width', 'height'],
          },
          'packed_dimensions_cm': {
            'type': 'OBJECT',
            'properties': {
              'length': {'type': 'NUMBER', 'nullable': true},
              'width': {'type': 'NUMBER', 'nullable': true},
              'height': {'type': 'NUMBER', 'nullable': true},
            },
            'required': ['length', 'width', 'height'],
          },
          'packed_space_m3': {
            'type': 'OBJECT',
            'properties': {
              'min': {'type': 'NUMBER', 'nullable': true},
              'max': {'type': 'NUMBER', 'nullable': true},
            },
            'required': ['min', 'max'],
          },
          'dimension_source': {
            'type': 'STRING',
            'enum': [
              'packaging_or_product_label',
              'visual_estimate',
              'mixed',
              'unknown',
            ],
          },
          'visible_product_reference': {'type': 'STRING'},
          'packing_note': {'type': 'STRING'},
          'estimated_weight_kg': {
            'type': 'OBJECT',
            'properties': {
              'min': {'type': 'NUMBER', 'nullable': true},
              'max': {'type': 'NUMBER', 'nullable': true},
            },
            'required': ['min', 'max'],
          },
          'material': {'type': 'STRING'},
          'confidence': {'type': 'NUMBER'},
        },
        'required': [
          'item_name',
          'quantity',
          'suitable_vehicle_type',
          'is_disassemblable',
          'dimensions_cm',
          'disassembled_dimensions_cm',
          'packed_dimensions_cm',
          'packed_space_m3',
          'dimension_source',
          'visible_product_reference',
          'packing_note',
          'estimated_weight_kg',
          'material',
          'confidence',
        ],
      },
    },
  },
  'required': ['recommended_vehicle_type_code', 'products'],
};
