import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:main/models/shipment.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';

class CargoImageAnalysisService {
  /// When [geminiApiKey] is set (from `lib/gemini-key.json` at build time) the
  /// photo goes straight to Gemini. Otherwise it goes through the backend.
  CargoImageAnalysisService({
    this._client,
    String geminiApiKey = const String.fromEnvironment('GEMINI_API_KEY'),
  }) : _geminiApiKey = geminiApiKey.trim();

  final http.Client? _client;
  final String _geminiApiKey;

  static const _geminiModel = 'gemini-3.5-flash-lite';
  static const _geminiTimeout = Duration(seconds: 90);
  static const _requestTimeout = Duration(seconds: 95);
  static const _vehicleTypeCodes = [
    'small_pickup',
    'quarter_truck',
    'jumbo',
    'heavy_truck',
  ];

  /// Rate limiting: maximum 10 requests per minute
  static const _maxRequestsPerMinute = 10;
  static final List<DateTime> _requestTimestamps = [];

  Future<CargoAiAnalysis> analyze({
    required List<int> imageBytes,
    required String contentType,
    List<ShipmentCargoCategory> categories = const [],
  }) async {
    _enforceRateLimit();

    if (imageBytes.isEmpty) {
      throw const CargoAnalysisException(
        code: 'INVALID_IMAGE',
        message: 'Choose a non-empty cargo photo.',
      );
    }
    if (imageBytes.length > 5 * 1024 * 1024) {
      throw const CargoAnalysisException(
        code: 'IMAGE_TOO_LARGE',
        message: 'Image size exceeds 5MB limit. Please compress the image.',
      );
    }

    final normalizedContentType = contentType.trim().toLowerCase();
    if (!const {
      'image/jpeg',
      'image/png',
      'image/webp',
    }.contains(normalizedContentType)) {
      throw const CargoAnalysisException(
        code: 'INVALID_CONTENT_TYPE',
        message: 'Choose a JPEG, PNG, or WebP cargo photo.',
      );
    }

    final response = _geminiApiKey.isEmpty
        ? await AuthService.apiRequest(
            method: 'POST',
            endpoint: '/ai/cargo/analyze',
            bytes: imageBytes,
            contentType: normalizedContentType,
            timeout: _requestTimeout,
          )
        : await _analyzeWithGemini(
            imageBytes: imageBytes,
            contentType: normalizedContentType,
            categories: _categoryLabels(categories),
          );

    _recordRequest();

    return _parseResponse(response);
  }

  /// Catalog categories by code, or the default ones if it is not loaded.
  Map<String, String> _categoryLabels(List<ShipmentCargoCategory> categories) {
    final labels = {
      for (final category in categories)
        if (category.code case final code? when code.isNotEmpty)
          code: category.displayName('ar'),
    };
    return labels.isEmpty ? _defaultCategories : labels;
  }

  Future<Map<String, dynamic>> _analyzeWithGemini({
    required List<int> imageBytes,
    required String contentType,
    required Map<String, String> categories,
  }) async {
    final client = _client ?? http.Client();
    final http.Response response;
    try {
      response = await client
          .post(
            Uri.https(
              'generativelanguage.googleapis.com',
              '/v1beta/models/$_geminiModel:generateContent',
            ),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': _geminiApiKey,
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': _prompt(categories)},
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
                'responseSchema': _responseSchema(categories.keys.toList()),
              },
            }),
          )
          .timeout(_geminiTimeout);
    } on TimeoutException {
      throw const CargoAnalysisException(
        code: 'AI_TIMEOUT',
        message: 'Image analysis timed out. Please try again.',
      );
    } on http.ClientException {
      throw const CargoAnalysisException(
        code: 'AI_PROVIDER_UNAVAILABLE',
        message: 'Could not reach Gemini. Check the internet connection.',
      );
    } finally {
      if (_client == null) client.close();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CargoAnalysisException(
        code: 'AI_PROVIDER_ERROR',
        message:
            'Gemini image analysis failed (HTTP ${response.statusCode}). '
            'Check the API key and its quota.',
      );
    }

    try {
      final payload = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      final candidate = (payload['candidates'] as List).first as Map;
      final parts = (candidate['content'] as Map)['parts'] as List;
      final text = parts
          .map((part) => (part as Map)['text'])
          .whereType<String>()
          .join();
      return Map<String, dynamic>.from(jsonDecode(text) as Map);
    } catch (_) {
      throw const CargoAnalysisException(
        code: 'AI_INVALID_RESPONSE',
        message: 'Image analysis returned an invalid response.',
      );
    }
  }

  /// Enforce rate limiting - max 10 requests per minute
  void _enforceRateLimit() {
    final now = DateTime.now();
    final oneMinuteAgo = now.subtract(const Duration(minutes: 1));

    // Remove timestamps older than 1 minute
    _requestTimestamps.removeWhere((ts) => ts.isBefore(oneMinuteAgo));

    if (_requestTimestamps.length >= _maxRequestsPerMinute) {
      // Calculate wait time until oldest request expires
      final oldest = _requestTimestamps.first;
      final waitTime = oldest.add(const Duration(minutes: 1)).difference(now);
      throw CargoAnalysisException(
        code: 'RATE_LIMIT_EXCEEDED',
        message:
            'Too many analysis requests. Please wait ${waitTime.inSeconds + 1} seconds before trying again.',
      );
    }
  }

  /// Record a successful request timestamp
  void _recordRequest() {
    _requestTimestamps.add(DateTime.now());
  }

  CargoAiAnalysis _parseResponse(Map<String, dynamic> response) {
    final rawProducts = response['products'];
    if (rawProducts is! List) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message: 'Image analysis response is missing products.',
      );
    }
    if (rawProducts.any((product) => product is! Map)) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message: 'Image analysis contains an invalid cargo item.',
      );
    }
    final products = <CargoAiProduct>[];
    for (final product in rawProducts) {
      try {
        products.add(
          CargoAiProduct.fromJson(Map<String, dynamic>.from(product as Map)),
        );
      } on FormatException {
        throw const CargoAnalysisException(
          code: 'INVALID_RESPONSE',
          message: 'Image analysis contains an invalid cargo item.',
        );
      }
    }
    if (products.isEmpty) {
      throw const CargoAnalysisException(
        code: 'NO_ITEMS_DETECTED',
        message: 'No cargo items were detected in this image.',
      );
    }
    final recommendedVehicleTypeCode =
        response['recommended_vehicle_type_code'];
    if (recommendedVehicleTypeCode is! String ||
        !_vehicleTypeCodes.contains(recommendedVehicleTypeCode)) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message:
            'Image analysis response is missing a valid recommended vehicle.',
      );
    }
    // Optional: a backend without this field still returns a valid estimate.
    final categoryCode = response['recommended_cargo_category_code'];
    return CargoAiAnalysis(
      products: products,
      recommendedVehicleTypeCode: recommendedVehicleTypeCode,
      recommendedCargoCategoryCode:
          categoryCode is String && categoryCode.trim().isNotEmpty
          ? categoryCode.trim()
          : null,
    );
  }
}

/// Custom exception for cargo analysis errors
class CargoAnalysisException implements Exception {
  const CargoAnalysisException({required this.code, required this.message});

  final String code;
  final String message;

  @override
  String toString() => message;
}

const _defaultCategories = {
  'furniture': 'أثاث',
  'appliances': 'أجهزة',
  'goods': 'بضاعة',
  'machinery': 'مكن ومعدات',
  'other': 'أخرى',
};

String _prompt(Map<String, String> categories) =>
    '''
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
- اختر في recommended_cargo_category_code نوعاً واحداً للشحنة كلها من القائمة التالية، حسب طبيعة العناصر. إذا كانت الشحنة مختلطة اختر النوع الذي يشغل أكبر مساحة، واستخدم other فقط إذا كان موجوداً في القائمة ولم يناسبها أي نوع آخر:
${categories.entries.map((entry) => '  ${entry.key} (${entry.value})').join('\n')}
- أرجع JSON فقط وفق المخطط المحدد.
''';

Map<String, dynamic> _responseSchema(List<String> categoryCodes) => {
  'type': 'OBJECT',
  'properties': {
    'recommended_vehicle_type_code': {
      'type': 'STRING',
      'enum': ['small_pickup', 'quarter_truck', 'jumbo', 'heavy_truck'],
    },
    'recommended_cargo_category_code': {
      'type': 'STRING',
      'enum': categoryCodes,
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
  'required': [
    'recommended_vehicle_type_code',
    'recommended_cargo_category_code',
    'products',
  ],
};
