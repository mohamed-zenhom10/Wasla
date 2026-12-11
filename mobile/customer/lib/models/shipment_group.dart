/// Represents a pickup location for a group order
class GroupPickup {
  const GroupPickup({
    required this.address,
    required this.latitude,
    required this.longitude,
    this.notes,
    this.zoneId,
    this.pickupAt,
    this.pickupWindowStart,
    this.pickupWindowEnd,
    this.pickupType = 'now',
    this.recipientName,
    this.recipientPhone,
  });

  final String address;
  final double latitude;
  final double longitude;
  final String? notes;
  final String? zoneId;
  final DateTime? pickupAt;
  final DateTime? pickupWindowStart;
  final DateTime? pickupWindowEnd;
  final String pickupType; // 'now' or 'scheduled'
  final String? recipientName;
  final String? recipientPhone;

  Map<String, dynamic> toJson() => {
    'address': address,
    'lat': latitude,
    'lng': longitude,
    if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    if (pickupAt != null) 'pickupAt': pickupAt!.toUtc().toIso8601String(),
    if (pickupWindowStart != null)
      'pickupWindowStart': pickupWindowStart!.toUtc().toIso8601String(),
    if (pickupWindowEnd != null)
      'pickupWindowEnd': pickupWindowEnd!.toUtc().toIso8601String(),
    'pickupType': pickupType,
    if (recipientName != null && recipientName!.trim().isNotEmpty)
      'recipientName': recipientName!.trim(),
    if (recipientPhone != null && recipientPhone!.trim().isNotEmpty)
      'recipientPhone': recipientPhone!.trim(),
  };

  factory GroupPickup.fromJson(Map<String, dynamic> json) => GroupPickup(
    address: json['address']?.toString() ?? '',
    latitude: (json['lat'] as num?)?.toDouble() ?? 0,
    longitude: (json['lng'] as num?)?.toDouble() ?? 0,
    notes: json['notes']?.toString(),
    zoneId: json['zoneId']?.toString(),
    pickupAt: DateTime.tryParse(json['pickupAt']?.toString() ?? ''),
    pickupWindowStart:
        DateTime.tryParse(json['pickupWindowStart']?.toString() ?? ''),
    pickupWindowEnd: DateTime.tryParse(json['pickupWindowEnd']?.toString() ?? ''),
    pickupType: json['pickupType']?.toString() ?? 'now',
    recipientName: json['recipientName']?.toString(),
    recipientPhone: json['recipientPhone']?.toString(),
  );
}

/// Represents a single stop in a group order
class GroupStop {
  const GroupStop({
    required this.id,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.notes,
    this.zoneId,
    this.sequence,
    this.status,
    this.shipmentId,
    this.estimatedArrival,
    this.actualArrival,
    this.deliveryCode,
    // Stop-specific cargo fields
    this.cargoCategoryId,
    this.sizeOptionId,
    this.cargoDescription,
    this.itemCount,
    this.isFragile,
    this.weightKg,
    this.dropoffAddress,
    this.dropoffLatitude,
    this.dropoffLongitude,
    this.paymentMethod,
    this.farePaidBy,
    this.recipientName,
    this.recipientPhone,
    this.photos = const [],
  });

  final String id;
  final String address;
  final double latitude;
  final double longitude;
  final String? notes;
  final String? zoneId;
  final int? sequence;
  final String? status;
  final String? shipmentId;
  final DateTime? estimatedArrival;
  final DateTime? actualArrival;
  final String? deliveryCode;
  // Stop-specific cargo fields
  final String? cargoCategoryId;
  final String? sizeOptionId;
  final String? cargoDescription;
  final int? itemCount;
  final bool? isFragile;
  final double? weightKg;
  final String? dropoffAddress;
  final double? dropoffLatitude;
  final double? dropoffLongitude;
  final String? paymentMethod;
  final String? farePaidBy;
  final String? recipientName;
  final String? recipientPhone;
  final List<String> photos;

  Map<String, dynamic> toJson() => {
    'id': id,
    'address': address,
    'lat': latitude,
    'lng': longitude,
    if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    if (sequence != null) 'sequence': sequence,
    if (cargoCategoryId != null && cargoCategoryId!.trim().isNotEmpty)
      'cargoCategoryId': cargoCategoryId!.trim(),
    if (sizeOptionId != null && sizeOptionId!.trim().isNotEmpty)
      'sizeOptionId': sizeOptionId!.trim(),
    if (cargoDescription != null && cargoDescription!.trim().isNotEmpty)
      'cargoDescription': cargoDescription!.trim(),
    if (itemCount != null) 'itemCount': itemCount,
    if (isFragile != null) 'isFragile': isFragile,
    if (weightKg != null) 'weightKg': weightKg,
    if (dropoffAddress != null && dropoffAddress!.trim().isNotEmpty)
      'dropoffAddress': dropoffAddress!.trim(),
    if (dropoffLatitude != null) 'dropoffLat': dropoffLatitude,
    if (dropoffLongitude != null) 'dropoffLng': dropoffLongitude,
    if (paymentMethod != null && paymentMethod!.trim().isNotEmpty)
      'paymentMethod': paymentMethod!.trim(),
    if (farePaidBy != null && farePaidBy!.trim().isNotEmpty)
      'farePaidBy': farePaidBy!.trim(),
    if (recipientName != null && recipientName!.trim().isNotEmpty)
      'recipientName': recipientName!.trim(),
    if (recipientPhone != null && recipientPhone!.trim().isNotEmpty)
      'recipientPhone': recipientPhone!.trim(),
    if (photos.isNotEmpty) 'photos': photos,
  };

  factory GroupStop.fromJson(Map<String, dynamic> json) => GroupStop(
    id: json['id']?.toString() ?? '',
    address: json['address']?.toString() ?? '',
    latitude: (json['lat'] as num?)?.toDouble() ?? 0,
    longitude: (json['lng'] as num?)?.toDouble() ?? 0,
    notes: json['notes']?.toString(),
    zoneId: json['zoneId']?.toString(),
    sequence: (json['sequence'] as num?)?.toInt(),
    status: json['status']?.toString(),
    shipmentId: json['shipmentId']?.toString(),
    estimatedArrival:
        DateTime.tryParse(json['estimatedArrival']?.toString() ?? ''),
    actualArrival: DateTime.tryParse(json['actualArrival']?.toString() ?? ''),
    deliveryCode: json['deliveryCode']?.toString(),
    cargoCategoryId: json['cargoCategoryId']?.toString(),
    sizeOptionId: json['sizeOptionId']?.toString(),
    cargoDescription: json['cargoDescription']?.toString(),
    itemCount: (json['itemCount'] as num?)?.toInt(),
    isFragile: json['isFragile'] as bool?,
    weightKg: (json['weightKg'] as num?)?.toDouble(),
    dropoffAddress: json['dropoffAddress']?.toString(),
    dropoffLatitude: (json['dropoffLat'] as num?)?.toDouble(),
    dropoffLongitude: (json['dropoffLng'] as num?)?.toDouble(),
    paymentMethod: json['paymentMethod']?.toString(),
    farePaidBy: json['farePaidBy']?.toString(),
    recipientName: json['recipientName']?.toString(),
    recipientPhone: json['recipientPhone']?.toString(),
    photos: (json['photos'] as List?)?.map((e) => e.toString()).toList() ?? [],
  );

  GroupStop copyWith({
    String? id,
    String? address,
    double? latitude,
    double? longitude,
    String? notes,
    String? zoneId,
    int? sequence,
    String? status,
    String? shipmentId,
    DateTime? estimatedArrival,
    DateTime? actualArrival,
    String? deliveryCode,
    String? cargoCategoryId,
    String? sizeOptionId,
    String? cargoDescription,
    int? itemCount,
    bool? isFragile,
    double? weightKg,
    String? dropoffAddress,
    double? dropoffLatitude,
    double? dropoffLongitude,
    String? paymentMethod,
    String? farePaidBy,
    String? recipientName,
    String? recipientPhone,
    List<String>? photos,
  }) {
    return GroupStop(
      id: id ?? this.id,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      notes: notes ?? this.notes,
      zoneId: zoneId ?? this.zoneId,
      sequence: sequence ?? this.sequence,
      status: status ?? this.status,
      shipmentId: shipmentId ?? this.shipmentId,
      estimatedArrival: estimatedArrival ?? this.estimatedArrival,
      actualArrival: actualArrival ?? this.actualArrival,
      deliveryCode: deliveryCode ?? this.deliveryCode,
      cargoCategoryId: cargoCategoryId ?? this.cargoCategoryId,
      sizeOptionId: sizeOptionId ?? this.sizeOptionId,
      cargoDescription: cargoDescription ?? this.cargoDescription,
      itemCount: itemCount ?? this.itemCount,
      isFragile: isFragile ?? this.isFragile,
      weightKg: weightKg ?? this.weightKg,
      dropoffAddress: dropoffAddress ?? this.dropoffAddress,
      dropoffLatitude: dropoffLatitude ?? this.dropoffLatitude,
      dropoffLongitude: dropoffLongitude ?? this.dropoffLongitude,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      farePaidBy: farePaidBy ?? this.farePaidBy,
      recipientName: recipientName ?? this.recipientName,
      recipientPhone: recipientPhone ?? this.recipientPhone,
      photos: photos ?? this.photos,
    );
  }
}

/// Represents a quote for a group order
class GroupQuote {
  const GroupQuote({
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
    this.vehicleTypeNameEn,
    this.vehicleTypeNameAr,
    this.vehicleTypeImageUrl,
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
  final String? vehicleTypeNameEn;
  final String? vehicleTypeNameAr;
  final String? vehicleTypeImageUrl;

  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  factory GroupQuote.fromJson(Map<String, dynamic> json) => GroupQuote(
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
    vehicleTypeNameEn: json['vehicleTypeNameEn']?.toString(),
    vehicleTypeNameAr: json['vehicleTypeNameAr']?.toString(),
    vehicleTypeImageUrl: json['vehicleTypeImageUrl']?.toString(),
  );
}

/// Represents tracking information for a group order
class GroupTracking {
  const GroupTracking({
    required this.groupStatus,
    this.tripId,
    this.tripStatus,
    this.signal,
    this.nextStop,
    this.driverLocation,
    this.driverAccuracyM,
    this.distanceToNextStopM,
    this.stops = const [],
  });

  final String groupStatus;
  final String? tripId;
  final String? tripStatus;
  final String? signal;
  final String? nextStop;
  final GroupLocation? driverLocation;
  final double? driverAccuracyM;
  final int? distanceToNextStopM;
  final List<GroupStopTracking> stops;

  factory GroupTracking.fromJson(Map<String, dynamic> json) {
    final raw = json['tracking'] is Map
        ? Map<String, dynamic>.from(json['tracking'] as Map)
        : json;

    final location = raw['driverLocation'];
    GroupLocation? driverLocation;
    double? accuracy;
    if (location is Map) {
      final map = Map<String, dynamic>.from(location);
      driverLocation = GroupLocation(
        address: '',
        latitude: (map['lat'] as num?)?.toDouble() ?? 0,
        longitude: (map['lng'] as num?)?.toDouble() ?? 0,
      );
      accuracy = (map['accuracyM'] as num?)?.toDouble();
    }

    return GroupTracking(
      groupStatus: raw['groupStatus']?.toString() ?? '',
      tripId: raw['tripId']?.toString(),
      tripStatus: raw['tripStatus']?.toString(),
      signal: raw['signal']?.toString(),
      nextStop: raw['nextStop']?.toString(),
      driverLocation: driverLocation,
      driverAccuracyM: accuracy,
      distanceToNextStopM: (raw['distanceToNextStopM'] as num?)?.toInt(),
      stops: (raw['stops'] as List? ?? const [])
          .whereType<Map>()
          .map((item) =>
              GroupStopTracking.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
    );
  }
}

/// Simple location class for group tracking
class GroupLocation {
  const GroupLocation({
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String address;
  final double latitude;
  final double longitude;
}

/// Tracking info for individual stops in a group
class GroupStopTracking {
  const GroupStopTracking({
    required this.id,
    required this.address,
    required this.status,
    this.sequence,
    this.estimatedArrival,
    this.actualArrival,
    this.distanceFromDriverM,
  });

  final String id;
  final String address;
  final String status;
  final int? sequence;
  final DateTime? estimatedArrival;
  final DateTime? actualArrival;
  final int? distanceFromDriverM;

  factory GroupStopTracking.fromJson(Map<String, dynamic> json) =>
      GroupStopTracking(
        id: json['id']?.toString() ?? '',
        address: json['address']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        sequence: (json['sequence'] as num?)?.toInt(),
        estimatedArrival:
            DateTime.tryParse(json['estimatedArrival']?.toString() ?? ''),
        actualArrival: DateTime.tryParse(json['actualArrival']?.toString() ?? ''),
        distanceFromDriverM: (json['distanceFromDriverM'] as num?)?.toInt(),
      );
}

/// Represents a shipment group (group order)
class ShipmentGroup {
  const ShipmentGroup({
    required this.id,
    required this.status,
    this.pickup,
    this.stops = const [],
    this.quotes = const [],
    this.acceptedQuote,
    this.trip,
    this.tracking,
    this.createdAt,
    this.cancelledAt,
    this.cancellationParty,
    this.cancellationReason,
    this.cancellationFee,
    this.totalAmount,
    this.groupDiscountAmount,
    this.cargoCategoryId,
    this.cargoDescription,
    this.isFragile,
    this.weightKg,
    this.helpersCount,
    this.paymentMethod,
    this.farePaidBy,
    this.timeline = const [],
  });

  final String id;
  final String status;
  final GroupPickup? pickup;
  final List<GroupStop> stops;
  final List<GroupQuote> quotes;
  final GroupQuote? acceptedQuote;
  final GroupTrip? trip;
  final GroupTracking? tracking;
  final DateTime? createdAt;
  final DateTime? cancelledAt;
  final String? cancellationParty;
  final String? cancellationReason;
  final String? cancellationFee;
  final String? totalAmount;
  final String? groupDiscountAmount;
  final String? cargoCategoryId;
  final String? cargoDescription;
  final bool? isFragile;
  final double? weightKg;
  final int? helpersCount;
  final String? paymentMethod;
  final String? farePaidBy;
  final List<GroupTimelineEntry> timeline;

  bool get isEditable =>
      status == 'draft' && acceptedQuote == null;

  bool get isCancellable => ['draft', 'searching_driver', 'driver_assigned']
      .contains(status);

  bool get canTrack =>
      ['driver_assigned', 'in_progress', 'loaded', 'delivered'].contains(status);

  factory ShipmentGroup.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? parseMap(Object? value) =>
        value is Map ? Map<String, dynamic>.from(value) : null;

    List<T> parseList<T>(
      Object? value,
      T Function(Map<String, dynamic>) parser,
    ) =>
        value is List
            ? value
                .whereType<Map>()
                .map((item) => parser(Map<String, dynamic>.from(item)))
                .toList()
            : <T>[];

    return ShipmentGroup(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'draft',
      pickup: parseMap(json['pickup']) == null
          ? null
          : GroupPickup.fromJson(parseMap(json['pickup'])!),
      stops: parseList(json['stops'], GroupStop.fromJson),
      quotes: parseList(json['quotes'], GroupQuote.fromJson),
      acceptedQuote: parseMap(json['acceptedQuote']) == null
          ? null
          : GroupQuote.fromJson(parseMap(json['acceptedQuote'])!),
      trip: parseMap(json['trip']) == null
          ? null
          : GroupTrip.fromJson(parseMap(json['trip'])!),
      tracking: json['tracking'] == null
          ? null
          : GroupTracking.fromJson(json),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      cancelledAt: DateTime.tryParse(json['cancelledAt']?.toString() ?? ''),
      cancellationParty: json['cancellationParty']?.toString(),
      cancellationReason: json['cancellationReason']?.toString(),
      cancellationFee: json['cancellationFee']?.toString(),
      totalAmount: json['totalAmount']?.toString(),
      groupDiscountAmount: json['groupDiscountAmount']?.toString(),
      cargoCategoryId: json['cargoCategoryId']?.toString(),
      cargoDescription: json['cargoDescription']?.toString(),
      isFragile: json['isFragile'] as bool?,
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      helpersCount: (json['helpersCount'] as num?)?.toInt(),
      paymentMethod: json['paymentMethod']?.toString(),
      farePaidBy: json['farePaidBy']?.toString(),
      timeline: parseList(json['timeline'], GroupTimelineEntry.fromJson),
    );
  }

  factory ShipmentGroup.fromResponse(Map<String, dynamic> response) {
    final raw = response['shipmentGroup'] ?? response['group'];
    if (raw is! Map) {
      throw const FormatException(
        'ShipmentGroup response is missing group data.',
      );
    }
    return ShipmentGroup.fromJson(Map<String, dynamic>.from(raw));
  }
}

/// Trip information for a group order
class GroupTrip {
  const GroupTrip({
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

  factory GroupTrip.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'] is Map
        ? Map<String, dynamic>.from(json['driver'] as Map)
        : null;
    final vehicle = json['vehicle'] is Map
        ? Map<String, dynamic>.from(json['vehicle'] as Map)
        : null;
    return GroupTrip(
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

/// Timeline entry for a group order
class GroupTimelineEntry {
  const GroupTimelineEntry({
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

  factory GroupTimelineEntry.fromJson(Map<String, dynamic> json) =>
      GroupTimelineEntry(
        from: json['from']?.toString(),
        to: json['to']?.toString() ?? '',
        by: json['by']?.toString() ?? '',
        reason: json['reason']?.toString(),
        at: DateTime.tryParse(json['at']?.toString() ?? ''),
      );
}

/// Paginated list of shipment groups
class ShipmentGroupPage {
  const ShipmentGroupPage({
    required this.groups,
    required this.page,
    required this.hasMore,
  });

  final List<ShipmentGroupListItem> groups;
  final int page;
  final bool hasMore;

  factory ShipmentGroupPage.fromJson(Map<String, dynamic> json) =>
      ShipmentGroupPage(
        groups: (json['groups'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  ShipmentGroupListItem.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(),
        page: (json['page'] as num?)?.toInt() ?? 1,
        hasMore: json['hasMore'] == true,
      );
}

/// Lightweight group item for list display
class ShipmentGroupListItem {
  const ShipmentGroupListItem({
    required this.id,
    required this.status,
    this.pickupAddress,
    this.stopsCount,
    this.totalAmount,
    this.createdAt,
    this.vehicleTypeId,
    this.nextStop,
    this.driverName,
    this.driverPhone,
  });

  final String id;
  final String status;
  final String? pickupAddress;
  final int? stopsCount;
  final String? totalAmount;
  final DateTime? createdAt;
  final String? vehicleTypeId;
  final String? nextStop;
  final String? driverName;
  final String? driverPhone;

  factory ShipmentGroupListItem.fromJson(Map<String, dynamic> json) =>
      ShipmentGroupListItem(
        id: json['id']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        pickupAddress:
            json['pickupAddress']?.toString() ?? json['pickup']?['address']?.toString(),
        stopsCount: (json['stopsCount'] as num?)?.toInt(),
        totalAmount: json['totalAmount']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
        vehicleTypeId: json['vehicleTypeId']?.toString(),
        nextStop: json['nextStop']?.toString(),
        driverName: json['driverName']?.toString(),
        driverPhone: json['driverPhone']?.toString(),
      );
}

/// Cancellation preview response
class CancellationPreview {
  const CancellationPreview({
    required this.willBeCancelled,
    required this.cancellationFee,
    this.cancellationReason,
    this.penaltyAmount,
  });

  final bool willBeCancelled;
  final String cancellationFee;
  final String? cancellationReason;
  final String? penaltyAmount;

  factory CancellationPreview.fromJson(Map<String, dynamic> json) =>
      CancellationPreview(
        willBeCancelled: json['willBeCancelled'] == true,
        cancellationFee: json['cancellationFee']?.toString() ?? '0.00',
        cancellationReason: json['cancellationReason']?.toString(),
        penaltyAmount: json['penaltyAmount']?.toString(),
      );
}

/// Result of cancellation
class CancellationResult {
  const CancellationResult({
    required this.success,
    required this.message,
    this.group,
    this.feeCharged,
  });

  final bool success;
  final String message;
  final ShipmentGroup? group;
  final String? feeCharged;

  factory CancellationResult.fromJson(Map<String, dynamic> json) =>
      CancellationResult(
        success: json['success'] == true,
        message: json['message']?.toString() ?? '',
        group: json['group'] is Map
            ? ShipmentGroup.fromJson(Map<String, dynamic>.from(json['group'] as Map))
            : null,
        feeCharged: json['feeCharged']?.toString(),
      );
}