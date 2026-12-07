class ShipmentLocation {
  const ShipmentLocation({
    required this.address,
    required this.latitude,
    required this.longitude,
    this.notes,
    this.zoneId,
  });

  final String address;
  final double latitude;
  final double longitude;
  final String? notes;
  final String? zoneId;

  Map<String, dynamic> toJson() => {
    'address': address,
    'lat': latitude,
    'lng': longitude,
    if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
  };

  factory ShipmentLocation.fromJson(Map<String, dynamic> json) =>
      ShipmentLocation(
        address: json['address']?.toString() ?? '',
        latitude: (json['lat'] as num?)?.toDouble() ?? 0,
        longitude: (json['lng'] as num?)?.toDouble() ?? 0,
        notes: json['notes']?.toString(),
        zoneId: json['zoneId']?.toString(),
      );
}

class ShipmentZone {
  const ShipmentZone({
    required this.id,
    required this.cityId,
    required this.code,
    required this.nameEn,
    this.nameAr,
    this.isActive = true,
  });

  final String id;
  final String cityId;
  final String code;
  final String nameEn;
  final String? nameAr;
  final bool isActive;

  factory ShipmentZone.fromJson(Map<String, dynamic> json) => ShipmentZone(
    id: json['id']?.toString() ?? '',
    cityId: json['cityId']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    nameEn: json['nameEn']?.toString() ?? '',
    nameAr: json['nameAr']?.toString(),
    isActive: json['isActive'] as bool? ?? true,
  );
}

class ShipmentPhoto {
  const ShipmentPhoto({required this.id, required this.url, this.uploadedAt});

  final String id;
  final String url;
  final DateTime? uploadedAt;

  factory ShipmentPhoto.fromJson(Map<String, dynamic> json) => ShipmentPhoto(
    id: json['id']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    uploadedAt: DateTime.tryParse(json['uploadedAt']?.toString() ?? ''),
  );
}

class ShipmentQuote {
  const ShipmentQuote({
    required this.id,
    required this.vehicleTypeId,
    required this.status,
    required this.recommended,
    required this.customerAmount,
    required this.helpersCount,
    required this.helpersAmount,
    required this.expiresAt,
    this.transportAmount,
    this.helperFee,
    this.returnDiscountAmount,
    this.groupDiscountAmount,
    this.couponDiscountAmount,
    this.amount,
    this.pricingSource,
    this.pricingDetails,
    this.acceptedAt,
  });

  final String id;
  final String vehicleTypeId;
  final String status;
  final bool recommended;
  final String customerAmount;
  final int helpersCount;
  final String helpersAmount;
  final DateTime? expiresAt;
  final String? transportAmount;
  final String? helperFee;
  final String? returnDiscountAmount;
  final String? groupDiscountAmount;
  final String? couponDiscountAmount;
  final String? amount;
  final String? pricingSource;
  final Map<String, dynamic>? pricingDetails;
  final DateTime? acceptedAt;

  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  factory ShipmentQuote.fromJson(Map<String, dynamic> json) => ShipmentQuote(
    id: json['id']?.toString() ?? '',
    vehicleTypeId: json['vehicleTypeId']?.toString() ?? '',
    status: json['status']?.toString() ?? '',
    recommended: json['recommended'] == true,
    customerAmount: json['customerAmount']?.toString() ?? '',
    helpersCount: (json['helpersCount'] as num?)?.toInt() ?? 0,
    helpersAmount: json['helpersAmount']?.toString() ?? '0.00',
    expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? ''),
    transportAmount: json['transportAmount']?.toString(),
    helperFee: json['helperFee']?.toString(),
    returnDiscountAmount: json['returnDiscountAmount']?.toString(),
    groupDiscountAmount: json['groupDiscountAmount']?.toString(),
    couponDiscountAmount: json['couponDiscountAmount']?.toString(),
    amount: json['amount']?.toString(),
    pricingSource: json['pricingSource']?.toString(),
    pricingDetails: json['pricingDetails'] is Map
        ? Map<String, dynamic>.from(json['pricingDetails'] as Map)
        : null,
    acceptedAt: DateTime.tryParse(json['acceptedAt']?.toString() ?? ''),
  );
}

class ShipmentTimelineEntry {
  const ShipmentTimelineEntry({
    this.from,
    required this.to,
    required this.by,
    this.reason,
    this.at,
  });

  final String? from;
  final String to;
  final String by;
  final String? reason;
  final DateTime? at;

  factory ShipmentTimelineEntry.fromJson(Map<String, dynamic> json) =>
      ShipmentTimelineEntry(
        from: json['from']?.toString(),
        to: json['to']?.toString() ?? '',
        by: json['by']?.toString() ?? '',
        reason: json['reason']?.toString(),
        at: DateTime.tryParse(json['at']?.toString() ?? ''),
      );
}

class ShipmentReview {
  const ShipmentReview({
    required this.id,
    required this.rating,
    this.vehicleRating,
    this.serviceRating,
    this.comment,
    this.tagIds = const [],
    this.createdAt,
  });

  final String id;
  final int rating;
  final int? vehicleRating;
  final int? serviceRating;
  final String? comment;
  final List<String> tagIds;
  final DateTime? createdAt;

  factory ShipmentReview.fromJson(Map<String, dynamic> json) => ShipmentReview(
    id: json['id']?.toString() ?? '',
    rating: (json['rating'] as num?)?.toInt() ?? 0,
    vehicleRating: (json['vehicleRating'] as num?)?.toInt(),
    serviceRating: (json['serviceRating'] as num?)?.toInt(),
    comment: json['comment']?.toString(),
    tagIds: (json['tagIds'] as List?)?.map((e) => e.toString()).toList() ?? [],
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'rating': rating,
    if (vehicleRating != null) 'vehicleRating': vehicleRating,
    if (serviceRating != null) 'serviceRating': serviceRating,
    if (comment != null && comment!.isNotEmpty) 'comment': comment,
    if (tagIds.isNotEmpty) 'tagIds': tagIds,
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
  };
}

class Shipment {
  const Shipment({
    required this.id,
    required this.status,
    this.cargoCategoryId,
    this.sizeOptionId,
    this.cargoDescription,
    this.itemCount,
    this.isFragile,
    this.weightKg,
    this.helpersCount,
    this.requestedVehicleTypeId,
    this.pickup,
    this.dropoff,
    this.pickupType,
    this.pickupAt,
    this.pickupWindowStart,
    this.pickupWindowEnd,
    this.paymentMethod,
    this.farePaidBy,
    this.recipientName,
    this.recipientPhone,
    this.routeDistanceM,
    this.routeDurationS,
    this.deliveryCode,
    this.createdAt,
    this.cancelledAt,
    this.cancellationParty,
    this.cancellationReason,
    this.photos = const [],
    this.quotes = const [],
    this.acceptedQuote,
    this.trip,
    this.timeline = const [],
    this.canReview = false,
    this.myReview,
    this.chat,
  });

  final String id;
  final String status;
  final String? cargoCategoryId;
  final String? sizeOptionId;
  final String? cargoDescription;
  final int? itemCount;
  final bool? isFragile;
  final double? weightKg;
  final int? helpersCount;
  final String? requestedVehicleTypeId;
  final ShipmentLocation? pickup;
  final ShipmentLocation? dropoff;
  final String? pickupType;
  final DateTime? pickupAt;
  final DateTime? pickupWindowStart;
  final DateTime? pickupWindowEnd;
  final String? paymentMethod;
  final String? farePaidBy;
  final String? recipientName;
  final String? recipientPhone;
  final int? routeDistanceM;
  final int? routeDurationS;
  final String? deliveryCode;
  final DateTime? createdAt;
  final DateTime? cancelledAt;
  final String? cancellationParty;
  final String? cancellationReason;
  final List<ShipmentPhoto> photos;
  final List<ShipmentQuote> quotes;
  final ShipmentQuote? acceptedQuote;
  final ShipmentTrip? trip;
  final List<ShipmentTimelineEntry> timeline;
  final bool canReview;
  final ShipmentReview? myReview;
  final Map<String, dynamic>? chat;

  bool get isEditable => status == 'draft' && acceptedQuote == null;

  factory Shipment.fromResponse(Map<String, dynamic> response) {
    final raw = response['shipment'];
    if (raw is! Map) {
      throw const FormatException(
        'Shipment response is missing shipment data.',
      );
    }
    return Shipment.fromJson(Map<String, dynamic>.from(raw));
  }

  factory Shipment.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? parseMap(Object? value) =>
        value is Map ? Map<String, dynamic>.from(value) : null;
    List<T> parseList<T>(
      Object? value,
      T Function(Map<String, dynamic>) parser,
    ) => value is List
        ? value
              .whereType<Map>()
              .map((item) => parser(Map<String, dynamic>.from(item)))
              .toList()
        : <T>[];

    return Shipment(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'draft',
      cargoCategoryId: json['cargoCategoryId']?.toString(),
      sizeOptionId: json['sizeOptionId']?.toString(),
      cargoDescription: json['cargoDescription']?.toString(),
      itemCount: (json['itemCount'] as num?)?.toInt(),
      isFragile: json['isFragile'] as bool?,
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      helpersCount: (json['helpersCount'] as num?)?.toInt(),
      requestedVehicleTypeId: json['requestedVehicleTypeId']?.toString(),
      pickup: parseMap(json['pickup']) == null
          ? null
          : ShipmentLocation.fromJson(parseMap(json['pickup'])!),
      dropoff: parseMap(json['dropoff']) == null
          ? null
          : ShipmentLocation.fromJson(parseMap(json['dropoff'])!),
      pickupType: json['pickupType']?.toString(),
      pickupAt: DateTime.tryParse(json['pickupAt']?.toString() ?? ''),
      pickupWindowStart: DateTime.tryParse(
        json['pickupWindowStart']?.toString() ?? '',
      ),
      pickupWindowEnd: DateTime.tryParse(
        json['pickupWindowEnd']?.toString() ?? '',
      ),
      paymentMethod: json['paymentMethod']?.toString(),
      farePaidBy: json['farePaidBy']?.toString(),
      recipientName:
          parseMap(json['recipient'])?['name']?.toString() ??
          json['recipientName']?.toString(),
      recipientPhone:
          parseMap(json['recipient'])?['phone']?.toString() ??
          json['recipientPhone']?.toString(),
      routeDistanceM: (json['routeDistanceM'] as num?)?.toInt(),
      routeDurationS: (json['routeDurationS'] as num?)?.toInt(),
      deliveryCode: json['deliveryCode']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      cancelledAt: DateTime.tryParse(json['cancelledAt']?.toString() ?? ''),
      cancellationParty: json['cancellationParty']?.toString(),
      cancellationReason: json['cancellationReason']?.toString(),
      photos: parseList(json['photos'], ShipmentPhoto.fromJson),
      quotes: parseList(json['quotes'], ShipmentQuote.fromJson),
      acceptedQuote: parseMap(json['acceptedQuote']) == null
          ? null
          : ShipmentQuote.fromJson(parseMap(json['acceptedQuote'])!),
      trip: parseMap(json['trip']) == null
          ? null
          : ShipmentTrip.fromJson(parseMap(json['trip'])!),
      timeline: parseList(json['timeline'], ShipmentTimelineEntry.fromJson),
      canReview: json['canReview'] == true,
      chat: json['chat'] is Map ? Map<String, dynamic>.from(json['chat'] as Map) : null,
      myReview: parseMap(json['myReview']) == null
          ? null
          : ShipmentReview.fromJson(parseMap(json['myReview'])!),
    );
  }
}

class ShipmentTrip {
  const ShipmentTrip({
    required this.id,
    required this.status,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicleTypeId,
    this.plateNumber,
    this.make,
    this.model,
    this.color,
    this.plannedStartAt,
    this.startedAt,
    this.loadedAt,
    this.deliveredAt,
  });

  final String id;
  final String status;
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleTypeId;
  final String? plateNumber;
  final String? make;
  final String? model;
  final String? color;
  final DateTime? plannedStartAt;
  final DateTime? startedAt;
  final DateTime? loadedAt;
  final DateTime? deliveredAt;

  factory ShipmentTrip.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'] is Map
        ? Map<String, dynamic>.from(json['driver'] as Map)
        : null;
    final vehicle = json['vehicle'] is Map
        ? Map<String, dynamic>.from(json['vehicle'] as Map)
        : null;
    return ShipmentTrip(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      driverId: driver?['id']?.toString() ?? json['driverId']?.toString(),
      driverName: driver?['name']?.toString() ?? json['driverName']?.toString(),
      driverPhone:
          driver?['phone']?.toString() ?? json['driverPhone']?.toString(),
      vehicleTypeId:
          vehicle?['vehicleTypeId']?.toString() ??
          json['vehicleTypeId']?.toString(),
      plateNumber: vehicle?['plateNumber']?.toString(),
      make: vehicle?['make']?.toString(),
      model: vehicle?['model']?.toString(),
      color: vehicle?['color']?.toString(),
      plannedStartAt: DateTime.tryParse(
        (json['plannedStartAt'] ?? json['plannedStart'])?.toString() ?? '',
      ),
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? ''),
      loadedAt: DateTime.tryParse(json['loadedAt']?.toString() ?? ''),
      deliveredAt: DateTime.tryParse(json['deliveredAt']?.toString() ?? ''),
    );
  }
}

class ShipmentListItem {
  const ShipmentListItem({
    required this.id,
    required this.status,
    this.pickupAddress,
    this.dropoffAddress,
    this.pickupWindowStart,
    this.vehicleTypeId,
    this.customerAmount,
    this.chat,
  });

  final String id;
  final String status;
  final String? pickupAddress;
  final String? dropoffAddress;
  final DateTime? pickupWindowStart;
  final String? vehicleTypeId;
  final String? customerAmount;
  final Map<String, dynamic>? chat;

  factory ShipmentListItem.fromJson(Map<String, dynamic> json) =>
      ShipmentListItem(
        id: json['id']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        pickupAddress: _nestedAddress(json['pickup'], json['pickupAddress']),
        dropoffAddress: _nestedAddress(json['dropoff'], json['dropoffAddress']),
        pickupWindowStart: DateTime.tryParse(
          (json['pickupWindowStart'] ?? json['pickupAt'])?.toString() ?? '',
        ),
        vehicleTypeId: json['vehicleTypeId']?.toString(),
        customerAmount: json['customerAmount']?.toString(),
        chat: json['chat'] is Map ? Map<String, dynamic>.from(json['chat'] as Map) : null,
      );

  static String? _nestedAddress(Object? nested, Object? direct) {
    if (direct is String) return direct;
    if (nested is Map) return nested['address']?.toString();
    return null;
  }
}

class ShipmentPage {
  const ShipmentPage({
    required this.shipments,
    required this.page,
    required this.hasMore,
  });

  final List<ShipmentListItem> shipments;
  final int page;
  final bool hasMore;

  factory ShipmentPage.fromJson(Map<String, dynamic> json) => ShipmentPage(
    shipments: (json['shipments'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (item) => ShipmentListItem.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(),
    page: (json['page'] as num?)?.toInt() ?? 1,
    hasMore: json['hasMore'] == true,
  );
}

class ShipmentSizeOption {
  const ShipmentSizeOption({
    required this.id,
    required this.categoryId,
    required this.nameEn,
    this.nameAr,
    this.code,
    this.approxVolumeM3,
    this.sortOrder,
    this.isActive = true,
  });

  final String id;
  final String categoryId;
  final String nameEn;
  final String? nameAr;
  final String? code;
  final double? approxVolumeM3;
  final int? sortOrder;
  final bool isActive;

  String displayName(String language) {
    final normalized = language.trim().toLowerCase();
    if (normalized == 'ar') {
      final arabic = nameAr?.trim();
      if (arabic != null && arabic.isNotEmpty) return arabic;
    }
    return nameEn;
  }

  factory ShipmentSizeOption.fromJson(Map<String, dynamic> json) =>
      ShipmentSizeOption(
        id: json['id']?.toString() ?? '',
        categoryId: json['categoryId']?.toString() ?? '',
        nameEn: json['nameEn']?.toString() ?? '',
        nameAr: json['nameAr']?.toString(),
        code: json['code']?.toString(),
        approxVolumeM3: (json['approxVolumeM3'] as num?)?.toDouble(),
        sortOrder: (json['sortOrder'] as num?)?.toInt(),
        isActive: json['isActive'] as bool? ?? true,
      );
}

class ShipmentCargoCategory {
  const ShipmentCargoCategory({
    required this.id,
    required this.nameEn,
    this.nameAr,
    this.code,
    this.sortOrder,
    this.isActive = true,
    this.sizes = const [],
  });

  final String id;
  final String nameEn;
  final String? nameAr;
  final String? code;
  final int? sortOrder;
  final bool isActive;
  final List<ShipmentSizeOption> sizes;

  String displayName(String language) {
    final normalized = language.trim().toLowerCase();
    if (normalized == 'ar') {
      final arabic = nameAr?.trim();
      if (arabic != null && arabic.isNotEmpty) return arabic;
    }
    return nameEn;
  }

  List<ShipmentSizeOption> get activeSizes {
    final active = sizes.where((size) => size.isActive).toList();
    active.sort(
      (a, b) =>
          (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0),
    );
    return active;
  }

  factory ShipmentCargoCategory.fromJson(Map<String, dynamic> json) =>
      ShipmentCargoCategory(
        id: json['id']?.toString() ?? '',
        nameEn: json['nameEn']?.toString() ?? '',
        nameAr: json['nameAr']?.toString(),
        code: json['code']?.toString(),
        sortOrder: (json['sortOrder'] as num?)?.toInt(),
        isActive: json['isActive'] as bool? ?? true,
        sizes: (json['sizes'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  ShipmentSizeOption.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(),
      );
}

class ShipmentVehicleType {
  const ShipmentVehicleType({
    required this.id,
    required this.nameEn,
    this.nameAr,
    this.code,
    this.imageUrl,
    this.maxPayloadKg,
    this.cargoVolumeM3,
    this.bedLengthM,
    this.bedWidthM,
    this.bedHeightM,
    this.suitableForAr,
    this.suitableForEn,
    this.baseFare,
    this.perKmRate,
    this.helperFee,
    this.minLicenseCategory,
    this.isActive = true,
    this.sortOrder,
  });

  final String id;
  final String nameEn;
  final String? nameAr;
  final String? code;
  final String? imageUrl;
  final double? maxPayloadKg;
  final double? cargoVolumeM3;
  final double? bedLengthM;
  final double? bedWidthM;
  final double? bedHeightM;
  final String? suitableForAr;
  final String? suitableForEn;
  final String? baseFare;
  final String? perKmRate;
  final String? helperFee;
  final String? minLicenseCategory;
  final bool isActive;
  final int? sortOrder;

  String displayName(String language) {
    final normalized = language.trim().toLowerCase();
    if (normalized == 'ar') {
      final arabic = nameAr?.trim();
      if (arabic != null && arabic.isNotEmpty) return arabic;
    }
    return nameEn;
  }

  factory ShipmentVehicleType.fromJson(Map<String, dynamic> json) =>
      ShipmentVehicleType(
        id: json['id']?.toString() ?? '',
        nameEn: json['nameEn']?.toString() ?? '',
        nameAr: json['nameAr']?.toString(),
        code: json['code']?.toString(),
        imageUrl: json['imageUrl']?.toString(),
        maxPayloadKg: (json['maxPayloadKg'] as num?)?.toDouble(),
        cargoVolumeM3: (json['cargoVolumeM3'] as num?)?.toDouble(),
        bedLengthM: (json['bedLengthM'] as num?)?.toDouble(),
        bedWidthM: (json['bedWidthM'] as num?)?.toDouble(),
        bedHeightM: (json['bedHeightM'] as num?)?.toDouble(),
        suitableForAr: json['suitableForAr']?.toString(),
        suitableForEn: json['suitableForEn']?.toString(),
        baseFare: json['baseFare']?.toString(),
        perKmRate: json['perKmRate']?.toString(),
        helperFee: json['helperFee']?.toString(),
        minLicenseCategory: json['minLicenseCategory']?.toString(),
        isActive: json['isActive'] as bool? ?? true,
        sortOrder: (json['sortOrder'] as num?)?.toInt(),
      );
}

class ShipmentCatalog {
  const ShipmentCatalog({
    required this.categories,
    required this.vehicleTypes,
    required this.minScheduleLeadMinutes,
    this.companyInstapayHandle,
    this.minTopupAmount,
    this.maxTopupAmount,
    this.commissionRate,
    this.cancellationFee,
    this.groupDiscountPct,
    this.maxGroupStops,
    this.minDriverAge,
    this.driverPayoutWeekday,
    this.cities = const [],
    this.reviewTags = const [],
  });

  final List<ShipmentCargoCategory> categories;
  final List<ShipmentVehicleType> vehicleTypes;
  final List<ShipmentCatalogCity> cities;
  final List<ShipmentReviewTag> reviewTags;
  final int minScheduleLeadMinutes;
  final String? companyInstapayHandle;
  final double? minTopupAmount;
  final double? maxTopupAmount;
  final double? commissionRate;
  final String? cancellationFee;
  final double? groupDiscountPct;
  final int? maxGroupStops;
  final int? minDriverAge;
  final int? driverPayoutWeekday;

  List<ShipmentCargoCategory> get activeCategories {
    final active = categories.where((item) => item.isActive).toList();
    active.sort((a, b) => (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0));
    return active;
  }

  List<ShipmentVehicleType> get activeVehicleTypes {
    final active = vehicleTypes.where((item) => item.isActive).toList();
    active.sort((a, b) => (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0));
    return active;
  }

  factory ShipmentCatalog.fromJson(Map<String, dynamic> json) {
    final settings = json['settings'];
    final settingsMap = settings is Map
        ? Map<String, dynamic>.from(settings)
        : <String, dynamic>{};
    return ShipmentCatalog(
      categories: (json['cargoCategories'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                ShipmentCargoCategory.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      vehicleTypes: (json['vehicleTypes'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                ShipmentVehicleType.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      cities: (json['cities'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                ShipmentCatalogCity.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      reviewTags: (json['reviewTags'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                ShipmentReviewTag.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      minScheduleLeadMinutes: (settingsMap['minScheduleLeadMinutes'] as num?)
              ?.toInt() ??
          30,
      companyInstapayHandle: settingsMap['companyInstapayHandle']?.toString(),
      minTopupAmount: _asDouble(settingsMap['minTopupAmount']),
      maxTopupAmount: _asDouble(settingsMap['maxTopupAmount']),
      commissionRate: _asDouble(settingsMap['commissionRate']),
      cancellationFee: settingsMap['cancellationFee']?.toString(),
      groupDiscountPct: _asDouble(settingsMap['groupDiscountPct']),
      maxGroupStops: (settingsMap['maxGroupStops'] as num?)?.toInt(),
      minDriverAge: (settingsMap['minDriverAge'] as num?)?.toInt(),
      driverPayoutWeekday: (settingsMap['driverPayoutWeekday'] as num?)?.toInt(),
    );
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    return null;
  }
}

class ShipmentCatalogCity {
  const ShipmentCatalogCity({
    required this.id,
    required this.code,
    required this.nameEn,
    this.nameAr,
    this.isActive = true,
    this.zones = const [],
  });

  final String id;
  final String code;
  final String nameEn;
  final String? nameAr;
  final bool isActive;
  final List<ShipmentZone> zones;

  factory ShipmentCatalogCity.fromJson(Map<String, dynamic> json) =>
      ShipmentCatalogCity(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        nameEn: json['nameEn']?.toString() ?? '',
        nameAr: json['nameAr']?.toString(),
        isActive: json['isActive'] as bool? ?? true,
        zones: (json['zones'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) => ShipmentZone.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(),
      );
}

class ShipmentReviewTag {
  const ShipmentReviewTag({
    required this.id,
    required this.code,
    required this.nameEn,
    this.nameAr,
    this.sentiment,
    this.direction,
    this.isActive = true,
  });

  final String id;
  final String code;
  final String nameEn;
  final String? nameAr;
  final String? sentiment;
  final String? direction;
  final bool isActive;

  factory ShipmentReviewTag.fromJson(Map<String, dynamic> json) =>
      ShipmentReviewTag(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        nameEn: json['nameEn']?.toString() ?? '',
        nameAr: json['nameAr']?.toString(),
        sentiment: json['sentiment']?.toString(),
        direction: json['direction']?.toString(),
        isActive: json['isActive'] as bool? ?? true,
      );
}
class ShipmentTracking {
  const ShipmentTracking({
    required this.shipmentStatus,
    this.tripId,
    this.tripStatus,
    this.signal,
    this.nextStop,
    this.driverLocation,
    this.driverAccuracyM,
    this.distanceToNextStopM,
  });

  final String shipmentStatus;
  final String? tripId;
  final String? tripStatus;
  final String? signal;
  final String? nextStop;
  final ShipmentLocation? driverLocation;
  final double? driverAccuracyM;
  final int? distanceToNextStopM;

  factory ShipmentTracking.fromJson(Map<String, dynamic> json) {
    final raw = json['tracking'] is Map
        ? Map<String, dynamic>.from(json['tracking'] as Map)
        : json;
    final location = raw['driverLocation'];
    ShipmentLocation? driverLocation;
    double? accuracy;
    if (location is Map) {
      final map = Map<String, dynamic>.from(location);
      driverLocation = ShipmentLocation(
        address: '',
        latitude: (map['lat'] as num?)?.toDouble() ?? 0,
        longitude: (map['lng'] as num?)?.toDouble() ?? 0,
      );
      accuracy = (map['accuracyM'] as num?)?.toDouble();
    }
    return ShipmentTracking(
      shipmentStatus: raw['shipmentStatus']?.toString() ?? '',
      tripId: raw['tripId']?.toString(),
      tripStatus: raw['tripStatus']?.toString(),
      signal: raw['signal']?.toString(),
      nextStop: raw['nextStop']?.toString(),
      driverLocation: driverLocation,
      driverAccuracyM: accuracy,
      distanceToNextStopM: (raw['distanceToNextStopM'] as num?)?.toInt(),
    );
  }
}
