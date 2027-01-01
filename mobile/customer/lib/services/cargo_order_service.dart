import 'dart:typed_data';

import 'package:main/models/shipment.dart';
import 'package:main/services/language_service.dart';

class CargoPhotoDraft {
  const CargoPhotoDraft({
    required this.bytes,
    required this.contentType,
    required this.fileName,
  });

  final Uint8List bytes;
  final String contentType;
  final String fileName;
}

class CargoAiAnalysis {
  const CargoAiAnalysis({
    required this.products,
    required this.recommendedVehicleTypeCode,
    this.recommendedCargoCategoryCode,
  });

  final List<CargoAiProduct> products;
  final String recommendedVehicleTypeCode;
  final String? recommendedCargoCategoryCode;

  double? get totalPackedSpaceMinM3 {
    if (products.any((product) => product.packedSpaceMinM3 == null)) {
      return null;
    }
    return products.fold<double>(
      0,
      (total, product) =>
          total + product.packedSpaceMinM3! * product.quantity,
    );
  }

  double? get totalPackedSpaceMaxM3 {
    if (products.any((product) => product.packedSpaceMaxM3 == null)) {
      return null;
    }
    return products.fold<double>(
      0,
      (total, product) =>
          total + product.packedSpaceMaxM3! * product.quantity,
    );
  }
}

class CargoAiProduct {
  const CargoAiProduct({
    required this.name,
    required this.quantity,
    required this.vehicleType,
    required this.isDisassemblable,
    required this.lengthCm,
    required this.widthCm,
    required this.heightCm,
    required this.disassembledLengthCm,
    required this.disassembledWidthCm,
    required this.disassembledHeightCm,
    required this.packedLengthCm,
    required this.packedWidthCm,
    required this.packedHeightCm,
    required this.packedSpaceMinM3,
    required this.packedSpaceMaxM3,
    required this.dimensionSource,
    required this.visibleProductReference,
    required this.packingNote,
    required this.minWeightKg,
    required this.maxWeightKg,
    required this.material,
    required this.confidence,
  });

  final String name;
  final int quantity;
  final String vehicleType;
  final bool? isDisassemblable;
  final double? lengthCm;
  final double? widthCm;
  final double? heightCm;
  final double? disassembledLengthCm;
  final double? disassembledWidthCm;
  final double? disassembledHeightCm;
  final double? packedLengthCm;
  final double? packedWidthCm;
  final double? packedHeightCm;
  final double? packedSpaceMinM3;
  final double? packedSpaceMaxM3;
  final String dimensionSource;
  final String visibleProductReference;
  final String packingNote;
  final double? minWeightKg;
  final double? maxWeightKg;
  final String material;
  final double confidence;

  factory CargoAiProduct.fromJson(Map<String, dynamic> json) {
    final dimensions = json['dimensions_cm'];
    final disassembledDimensions = json['disassembled_dimensions_cm'];
    final packedDimensions = json['packed_dimensions_cm'];
    final packedSpace = json['packed_space_m3'];
    final weight = json['estimated_weight_kg'];
    final rawDisassembly = json['is_disassemblable'];
    bool? isDisassemblable;
    if (rawDisassembly is bool) {
      isDisassemblable = rawDisassembly;
    }
    if (dimensions is! Map ||
        disassembledDimensions is! Map ||
        packedDimensions is! Map ||
        packedSpace is! Map ||
        weight is! Map ||
        (rawDisassembly != null && rawDisassembly is! bool)) {
      throw const FormatException('AI cargo dimensions or weight are missing.');
    }

    double? number(Object? value, String field) {
      if (value == null) return null;
      if (value is num) return value.toDouble();
      throw FormatException('AI cargo estimate field "$field" is invalid.');
    }

    final name = json['item_name'];
    final quantity = json['quantity'];
    final vehicleType = json['suitable_vehicle_type'];
    final material = json['material'];
    final dimensionSource = json['dimension_source'];
    final visibleProductReference = json['visible_product_reference'];
    final packingNote = json['packing_note'];
    final confidence = json['confidence'];
    if (name is! String ||
        name.trim().isEmpty ||
        quantity is! int ||
        quantity < 1 ||
        vehicleType is! String ||
        material is! String ||
        dimensionSource is! String ||
        !const {
          'packaging_or_product_label',
          'visual_estimate',
          'mixed',
          'unknown',
        }.contains(dimensionSource) ||
        visibleProductReference is! String ||
        packingNote is! String ||
        confidence is! num ||
        !confidence.isFinite ||
        confidence < 0 ||
        confidence > 1) {
      throw const FormatException('AI cargo item data is invalid.');
    }

    final lengthCm = number(dimensions['length'], 'length');
    final widthCm = number(dimensions['width'], 'width');
    final heightCm = number(dimensions['height'], 'height');
    final disassembledLengthCm = number(
      disassembledDimensions['length'],
      'disassembledLength',
    );
    final disassembledWidthCm = number(
      disassembledDimensions['width'],
      'disassembledWidth',
    );
    final disassembledHeightCm = number(
      disassembledDimensions['height'],
      'disassembledHeight',
    );
    final packedLengthCm = number(packedDimensions['length'], 'packedLength');
    final packedWidthCm = number(packedDimensions['width'], 'packedWidth');
    final packedHeightCm = number(packedDimensions['height'], 'packedHeight');
    final packedSpaceMinM3 = number(packedSpace['min'], 'packedSpaceMin');
    final packedSpaceMaxM3 = number(packedSpace['max'], 'packedSpaceMax');
    final minWeightKg = number(weight['min'], 'minWeightKg');
    final maxWeightKg = number(weight['max'], 'maxWeightKg');
    if ([
          lengthCm,
          widthCm,
          heightCm,
          disassembledLengthCm,
          disassembledWidthCm,
          disassembledHeightCm,
          packedLengthCm,
          packedWidthCm,
          packedHeightCm,
        ].any((value) => value != null && (!value.isFinite || value <= 0)) ||
        [
          packedSpaceMinM3,
          packedSpaceMaxM3,
        ].any((value) => value != null && (!value.isFinite || value <= 0)) ||
        [
          minWeightKg,
          maxWeightKg,
        ].any((value) => value != null && (!value.isFinite || value <= 0)) ||
        (minWeightKg != null &&
            maxWeightKg != null &&
            minWeightKg > maxWeightKg) ||
        (packedSpaceMinM3 != null &&
            packedSpaceMaxM3 != null &&
            packedSpaceMinM3 > packedSpaceMaxM3)) {
      throw const FormatException('AI cargo measurements are invalid.');
    }

    return CargoAiProduct(
      name: name.trim(),
      quantity: quantity,
      vehicleType: vehicleType,
      isDisassemblable: isDisassemblable,
      lengthCm: lengthCm,
      widthCm: widthCm,
      heightCm: heightCm,
      disassembledLengthCm: disassembledLengthCm,
      disassembledWidthCm: disassembledWidthCm,
      disassembledHeightCm: disassembledHeightCm,
      packedLengthCm: packedLengthCm,
      packedWidthCm: packedWidthCm,
      packedHeightCm: packedHeightCm,
      packedSpaceMinM3: packedSpaceMinM3,
      packedSpaceMaxM3: packedSpaceMaxM3,
      dimensionSource: dimensionSource,
      visibleProductReference: visibleProductReference.trim(),
      packingNote: packingNote.trim(),
      minWeightKg: minWeightKg,
      maxWeightKg: maxWeightKg,
      material: material,
      confidence: confidence.toDouble(),
    );
  }

  String get dimensionsLabel {
    final dimensions = [lengthCm, widthCm, heightCm];
    if (dimensions.every((value) => value == null)) return 'Unavailable';
    return dimensions
        .map((value) => value == null ? '?' : _formatNumber(value))
        .join(' × ');
  }

  String get weightLabel {
    if (minWeightKg == null && maxWeightKg == null) return 'Unavailable';
    final min = minWeightKg == null ? '?' : _formatNumber(minWeightKg!);
    final max = maxWeightKg == null ? '?' : _formatNumber(maxWeightKg!);
    return minWeightKg == maxWeightKg ? min : '$min–$max';
  }

  String get disassembledDimensionsLabel {
    final dimensions = [
      disassembledLengthCm,
      disassembledWidthCm,
      disassembledHeightCm,
    ];
    if (dimensions.every((value) => value == null)) return 'Unavailable';
    return dimensions
        .map((value) => value == null ? '?' : _formatNumber(value))
        .join(' × ');
  }

  String get packedDimensionsLabel {
    final dimensions = [packedLengthCm, packedWidthCm, packedHeightCm];
    if (dimensions.every((value) => value == null)) return 'Unavailable';
    return dimensions
        .map((value) => value == null ? '?' : _formatNumber(value))
        .join(' × ');
  }

  String get packedSpaceLabel {
    if (packedSpaceMinM3 == null && packedSpaceMaxM3 == null) {
      return 'Unavailable';
    }
    final min = packedSpaceMinM3 == null
        ? '?'
        : _formatNumber(packedSpaceMinM3!);
    final max = packedSpaceMaxM3 == null
        ? '?'
        : _formatNumber(packedSpaceMaxM3!);
    return packedSpaceMinM3 == packedSpaceMaxM3 ? min : '$min–$max';
  }

  String get dimensionSourceDescription => switch (dimensionSource) {
    'packaging_or_product_label' => 'بيانات العبوة أو مواصفات المنتج',
    'visual_estimate' => 'تقدير بصري',
    'mixed' => 'بيانات مقروءة وتقدير بصري',
    _ => 'المصدر غير واضح',
  };

  String get disassemblyDescription => switch (isDisassemblable) {
    true => 'قابلة للفك، الأبعاد بعد الفك: $disassembledDimensionsLabel سم',
    false => 'غير قابلة للفك',
    null => 'قابلية الفك غير مؤكدة',
  };

  String get dimensionsDescription => isDisassemblable == true
      ? '$name × $quantity: أبعادها وهي مجمعة $dimensionsLabel سم؛ '
            'أكبر قطعة بعد الفك $disassembledDimensionsLabel سم؛ '
            'بعد الرص $packedDimensionsLabel سم، مساحة $packedSpaceLabel م³ '
            'للقطعة. ${packingNote.isEmpty ? '' : '$packingNote. '}'
            '${visibleProductReference.isEmpty ? '' : 'النص الظاهر: $visibleProductReference. '}'
            'المصدر: $dimensionSourceDescription.'
      : '$name × $quantity: الأبعاد $dimensionsLabel سم؛ '
            'بعد الرص $packedDimensionsLabel سم، مساحة $packedSpaceLabel م³ '
            'للقطعة. ${packingNote.isEmpty ? '' : '$packingNote. '}'
            '${visibleProductReference.isEmpty ? '' : 'النص الظاهر: $visibleProductReference. '}'
            'المصدر: $dimensionSourceDescription.';

  static String _formatNumber(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}

class CargoOrderDraft {
  // Core booking flow fields aligned with Shipment model
  String category = '';
  String? categoryId;
  String? sizeOptionId;
  // Fix: Use cargoDescription to match Shipment model field name
  String cargoDescription = '';
  String pickupAddress = '';
  String dropoffAddress = '';
  double? pickupLatitude;
  double? pickupLongitude;
  double? dropoffLatitude;
  double? dropoffLongitude;
  String pickupNotes = '';
  String dropoffNotes = '';
  String size = 'Medium';
  // Remove cargo notes field (requirement #7)
  int itemCount = 1;
  bool isFragile = false;
  double? weightKg;
  int helpersCount = 0;
  String pickupType = 'now';
  String? requestedVehicleTypeId;
  DateTime? scheduledAt;
  String? paymentMethod = 'cash';
  String farePaidBy = 'sender';
  String recipientName = '';
  String recipientPhone = '';
  bool? backhaulAccepted;
  bool useAiEstimate = false;
  List<CargoAiProduct> aiProducts = [];
  String? aiRecommendedVehicleTypeCode;
  String? cargoDescriptionBeforeAi;
  String? cargoDimensionsTextBeforeAi;
  String cargoDimensionsText = '';
  double? weightKgBeforeAi;
  ShipmentCatalog? catalog;
  Shipment? shipment;
  ShipmentQuote? selectedQuote;
  final List<CargoPhotoDraft> photos = [];
  final Map<String, String> fieldErrors = {};
  final List<String> stops = [];

  // Helper method to access cargoDescription for compatibility
  String get description => cargoDescription;
  set description(String value) => cargoDescription = value;

  // Compatibility aliases for fields renamed to align with Shipment model.
  String get pickup => pickupAddress;
  set pickup(String value) => pickupAddress = value;

  String get destination => dropoffAddress;
  set destination(String value) => dropoffAddress = value;

  String? get vehicleId => requestedVehicleTypeId;
  set vehicleId(String? value) => requestedVehicleTypeId = value;

  bool get hasSamplePhoto => photos.isNotEmpty;

  String get descriptionForShipment {
    final dimensions = cargoDimensionsText.trim();
    return [
      cargoDescription.trim(),
      if (dimensions.isNotEmpty)
        'Cargo dimensions (visual estimate, cm; L × W × H): $dimensions',
    ].where((part) => part.isNotEmpty).join('\n');
  }

  String? get aiRecommendedVehicleTypeId {
    final code = aiRecommendedVehicleTypeCode;
    if (code == null) return null;
    for (final vehicle
        in catalog?.activeVehicleTypes ?? const <ShipmentVehicleType>[]) {
      if (vehicle.code == code) return vehicle.id;
    }
    return null;
  }

  String? get aiRecommendedVehicleTypeName {
    final code = aiRecommendedVehicleTypeCode;
    if (code == null) return null;
    for (final vehicle
        in catalog?.activeVehicleTypes ?? const <ShipmentVehicleType>[]) {
      if (vehicle.code == code) return vehicle.nameEn;
    }
    return null;
  }

  double? get totalAiPackedSpaceMinM3 {
    if (aiProducts.isEmpty ||
        aiProducts.any((product) => product.packedSpaceMinM3 == null)) {
      return null;
    }
    return aiProducts.fold<double>(
      0,
      (total, product) =>
          total + product.packedSpaceMinM3! * product.quantity,
    );
  }

  double? get totalAiPackedSpaceMaxM3 {
    if (aiProducts.isEmpty ||
        aiProducts.any((product) => product.packedSpaceMaxM3 == null)) {
      return null;
    }
    return aiProducts.fold<double>(
      0,
      (total, product) =>
          total + product.packedSpaceMaxM3! * product.quantity,
    );
  }

  void applyAiAnalysis(CargoAiAnalysis analysis) {
    applyAiProducts(analysis.products);
    aiRecommendedVehicleTypeCode = analysis.recommendedVehicleTypeCode;
    _applyAiCategory(analysis.recommendedCargoCategoryCode);
  }

  /// Fills the cargo category from the AI, never over the customer's choice.
  void _applyAiCategory(String? code) {
    if (code == null || categoryId != null) return;
    for (final item
        in catalog?.activeCategories ?? const <ShipmentCargoCategory>[]) {
      if (item.code != code) continue;
      category = LanguageService.displayName(item.nameAr, item.nameEn);
      categoryId = item.id;
      sizeOptionId = null;
      fieldErrors.remove('cargoCategoryId');
      return;
    }
  }

  void applyAiProducts(List<CargoAiProduct> products) {
    if (products.isEmpty) {
      throw ArgumentError.value(products, 'products', 'Must not be empty.');
    }
    final manualDescription =
        cargoDescriptionBeforeAi ??
        cargoDescription.split('\nAI detected cargo:').first.trim();
    cargoDescriptionBeforeAi ??= manualDescription;
    weightKgBeforeAi ??= weightKg;
    aiProducts = products;
    final detectedCargo = products
        .map(
          (product) =>
              '${product.name} × ${product.quantity} (${product.disassemblyDescription})',
        )
        .join('; ');
    cargoDimensionsTextBeforeAi ??= cargoDimensionsText;
    cargoDimensionsText = products
        .map((product) => product.dimensionsDescription)
        .join('; ');
    cargoDescription = [
      if (manualDescription.isNotEmpty) manualDescription,
      'AI detected cargo: $detectedCargo',
    ].join('\n');
    final estimatedWeight = aiEstimatedWeightKg;
    if (estimatedWeight != null) weightKg = estimatedWeight;
  }

  double? get aiEstimatedWeightKg {
    if (aiProducts.isEmpty) return null;
    final useMaximum = aiProducts.every(
      (product) => product.maxWeightKg != null,
    );
    final useMinimum = aiProducts.every(
      (product) => product.minWeightKg != null,
    );
    if (!useMaximum && !useMinimum) return null;
    return aiProducts.fold<double>(
      0,
      (total, product) =>
          total +
          (useMaximum ? product.maxWeightKg! : product.minWeightKg!) *
              product.quantity,
    );
  }

  void clearAiEstimate({bool clearCategory = false}) {
    if (aiProducts.isEmpty) return;
    if (clearCategory) {
      category = '';
      categoryId = null;
      sizeOptionId = null;
    }
    cargoDescription =
        cargoDescriptionBeforeAi ??
        cargoDescription.split('\nAI detected cargo:').first.trim();
    cargoDimensionsText = cargoDimensionsTextBeforeAi ?? '';
    weightKg = weightKgBeforeAi;
    aiProducts = [];
    aiRecommendedVehicleTypeCode = null;
    cargoDescriptionBeforeAi = null;
    cargoDimensionsTextBeforeAi = null;
    weightKgBeforeAi = null;
  }
}

class CargoActivityItem {
  const CargoActivityItem({
    required this.reference,
    required this.title,
    required this.route,
    required this.status,
    required this.dateLabel,
    this.isDemo = true,
  });

  final String reference;
  final String title;
  final String route;
  final String status;
  final String dateLabel;
  final bool isDemo;
}

class CargoOrderService {
  CargoOrderService._();

  static final List<CargoActivityItem> _activity = [];

  static List<CargoActivityItem> get activity => List.unmodifiable(_activity);
}
