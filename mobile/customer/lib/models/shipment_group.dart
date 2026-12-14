/// Exception thrown when a shipment group API call fails.
/// Preserves the backend error structure exactly as returned.
class ShipmentGroupException implements Exception {
  final String code;
  final String message;
  final String? field;
  final int? statusCode;
  final Map<String, dynamic>? details;

  const ShipmentGroupException({
    required this.code,
    required this.message,
    this.field,
    this.statusCode,
    this.details,
  });

  factory ShipmentGroupException.fromJson(
    Map<String, dynamic> json, {
    int? statusCode,
  }) {
    final error = json['error'] ?? json;
    return ShipmentGroupException(
      code: error['code'] as String? ?? 'UNKNOWN_ERROR',
      message: error['message'] as String? ?? 'An unknown error occurred',
      field: error['field'] as String?,
      statusCode: statusCode,
      details: error['details'] as Map<String, dynamic>?,
    );
  }

  @override
  String toString() =>
      'ShipmentGroupException(code: $code, message: $message, field: $field, statusCode: $statusCode)';
}

/// Paginated list of group orders for the customer.
class ShipmentGroupListPage {
  final List<ShipmentGroupListItem> groups;
  final int page;
  final bool hasMore;

  ShipmentGroupListPage({
    required this.groups,
    required this.page,
    required this.hasMore,
  });

  factory ShipmentGroupListPage.fromJson(Map<String, dynamic> json) {
    return ShipmentGroupListPage(
      groups: (json['groups'] as List? ?? [])
          .map((e) => ShipmentGroupListItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      page: json['page'] as int? ?? 1,
      hasMore: json['hasMore'] as bool? ?? false,
    );
  }
}

/// Single item in the group orders list.
class ShipmentGroupListItem {
  final String id;
  final String status;
  final String? pickupAddress;
  final int? stopsCount;
  final DateTime? pickupWindowStart;
  final String? vehicleTypeId;
  final String? customerAmount;
  final DateTime? createdAt;

  ShipmentGroupListItem({
    required this.id,
    required this.status,
    this.pickupAddress,
    this.stopsCount,
    this.pickupWindowStart,
    this.vehicleTypeId,
    this.customerAmount,
    this.createdAt,
  });

  factory ShipmentGroupListItem.fromJson(Map<String, dynamic> json) {
    return ShipmentGroupListItem(
      id: json['id'].toString(),
      status: json['status']?.toString() ?? 'draft',
      pickupAddress: json['pickupAddress'] as String?,
      stopsCount: (json['stopsCount'] as num?)?.toInt(),
      pickupWindowStart: DateTime.tryParse(
        json['pickupWindowStart']?.toString() ?? '',
      ),
      vehicleTypeId: json['vehicleTypeId']?.toString(),
      customerAmount: json['customerAmount']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    );
  }
}

/// Pickup location for a group order.
/// Matches API: address, lat, lng, notes, zoneId (no pickupType, pickupAt, recipientName, recipientPhone)
class GroupPickup {
  final String address;
  final double latitude;
  final double longitude;
  final String? notes;
  final String? zoneId;

  GroupPickup({
    required this.address,
    required this.latitude,
    required this.longitude,
    this.notes,
    this.zoneId,
  });

  factory GroupPickup.fromJson(Map<String, dynamic> json) {
    return GroupPickup(
      address: json['address'] as String,
      latitude:
          (json['lat'] as num?)?.toDouble() ??
          (json['latitude'] as num?)?.toDouble() ??
          0.0,
      longitude:
          (json['lng'] as num?)?.toDouble() ??
          (json['longitude'] as num?)?.toDouble() ??
          0.0,
      notes: json['notes'] as String?,
      zoneId: json['zoneId'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'address': address,
      'lat': latitude,
      'lng': longitude,
      if (notes != null) 'notes': notes,
      if (zoneId != null) 'zoneId': zoneId,
    };
  }
}

/// Drop-off stop for a group order.
class GroupStop {
  final String? id;
  final String address;
  final double latitude;
  final double longitude;
  final String? notes;
  final String? cargoDescription;
  final int? itemCount;
  final String? sizeOptionId;
  final bool? isFragile;
  final double? weightKg;
  final int order;
  final String? routeDistanceM;
  final String? routeDurationS;
  final String? paymentMethod;
  final String? farePaidBy;
  final GroupRecipient? recipient;
  final String? recipientName;
  final String? recipientPhone;
  final String? deliveryCode;
  final String? status;
  final List<GroupStopPhoto> photos;
  final String? cargoCategoryId;
  final GroupTrip? trip;

  GroupStop({
    this.id,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.notes,
    this.cargoDescription,
    this.itemCount,
    this.sizeOptionId,
    this.isFragile,
    this.weightKg,
    required this.order,
    this.routeDistanceM,
    this.routeDurationS,
    this.paymentMethod,
    this.farePaidBy,
    this.recipient,
    this.recipientName,
    this.recipientPhone,
    this.deliveryCode,
    this.status,
    this.photos = const [],
    this.cargoCategoryId,
    this.trip,
  });

  factory GroupStop.fromJson(Map<String, dynamic> json) {
    final dropoff = json['dropoff'] as Map<String, dynamic>? ?? json;
    final rawRecipient = json['recipient'] as Map<String, dynamic>?;
    return GroupStop(
      id: (json['id'] ?? json['shipmentId'])?.toString(),
      address: dropoff['address']?.toString() ?? '',
      latitude:
          (dropoff['lat'] as num?)?.toDouble() ??
          (dropoff['latitude'] as num?)?.toDouble() ??
          0.0,
      longitude:
          (dropoff['lng'] as num?)?.toDouble() ??
          (dropoff['longitude'] as num?)?.toDouble() ??
          0.0,
      notes: dropoff['notes'] as String?,
      cargoDescription:
          json['cargoDescription'] as String? ??
          dropoff['cargoDescription'] as String?,
      itemCount:
          (json['itemCount'] as num?)?.toInt() ??
          (dropoff['itemCount'] as num?)?.toInt(),
      sizeOptionId:
          json['sizeOptionId'] as String? ?? dropoff['sizeOptionId'] as String?,
      isFragile: json['isFragile'] as bool? ?? dropoff['isFragile'] as bool?,
      weightKg:
          (json['weightKg'] as num?)?.toDouble() ??
          (dropoff['weightKg'] as num?)?.toDouble(),
      order: (json['order'] as num?)?.toInt() ?? 1,
      routeDistanceM: json['routeDistanceM']?.toString(),
      routeDurationS: json['routeDurationS']?.toString(),
      paymentMethod:
          json['paymentMethod'] as String? ??
          dropoff['paymentMethod'] as String?,
      farePaidBy:
          json['farePaidBy'] as String? ?? dropoff['farePaidBy'] as String?,
      recipient: rawRecipient == null
          ? null
          : GroupRecipient.fromJson(rawRecipient),
      recipientName:
          rawRecipient?['name']?.toString() ??
          json['recipientName']?.toString(),
      recipientPhone:
          rawRecipient?['phone']?.toString() ??
          json['recipientPhone']?.toString(),
      deliveryCode: json['deliveryCode']?.toString(),
      status: json['status'] as String?,
      photos: (json['photos'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (photo) =>
                GroupStopPhoto.fromJson(Map<String, dynamic>.from(photo)),
          )
          .toList(),
      cargoCategoryId:
          json['cargoCategoryId'] as String? ??
          dropoff['cargoCategoryId'] as String?,
      trip: json['trip'] is Map
          ? GroupTrip.fromJson(Map<String, dynamic>.from(json['trip'] as Map))
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final dropoff = <String, dynamic>{
      'address': address,
      'lat': latitude,
      'lng': longitude,
      if (notes != null) 'notes': notes,
    };
    return {
      'dropoff': dropoff,
      if (cargoCategoryId != null) 'cargoCategoryId': cargoCategoryId,
      if (sizeOptionId != null) 'sizeOptionId': sizeOptionId,
      if (cargoDescription != null) 'cargoDescription': cargoDescription,
      if (itemCount != null) 'itemCount': itemCount,
      if (isFragile != null) 'isFragile': isFragile,
      if (weightKg != null) 'weightKg': weightKg,
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      if (farePaidBy != null) 'farePaidBy': farePaidBy,
      if (recipientName != null) 'recipientName': recipientName,
      if (recipientPhone != null) 'recipientPhone': recipientPhone,
    };
  }

  GroupStop copyWith({
    String? id,
    String? address,
    double? latitude,
    double? longitude,
    String? notes,
    String? cargoDescription,
    int? itemCount,
    String? sizeOptionId,
    bool? isFragile,
    double? weightKg,
    int? order,
    String? routeDistanceM,
    String? routeDurationS,
    String? paymentMethod,
    String? farePaidBy,
    GroupRecipient? recipient,
    String? recipientName,
    String? recipientPhone,
    String? deliveryCode,
    String? status,
    List<GroupStopPhoto>? photos,
    String? cargoCategoryId,
    GroupTrip? trip,
  }) {
    return GroupStop(
      id: id ?? this.id,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      notes: notes ?? this.notes,
      cargoDescription: cargoDescription ?? this.cargoDescription,
      itemCount: itemCount ?? this.itemCount,
      sizeOptionId: sizeOptionId ?? this.sizeOptionId,
      isFragile: isFragile ?? this.isFragile,
      weightKg: weightKg ?? this.weightKg,
      order: order ?? this.order,
      routeDistanceM: routeDistanceM ?? this.routeDistanceM,
      routeDurationS: routeDurationS ?? this.routeDurationS,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      farePaidBy: farePaidBy ?? this.farePaidBy,
      recipient: recipient ?? this.recipient,
      recipientName: recipientName ?? this.recipientName,
      recipientPhone: recipientPhone ?? this.recipientPhone,
      deliveryCode: deliveryCode ?? this.deliveryCode,
      status: status ?? this.status,
      photos: photos ?? this.photos,
      cargoCategoryId: cargoCategoryId ?? this.cargoCategoryId,
      trip: trip ?? this.trip,
    );
  }

  String? get shipmentId => id;
  List<String> get photoUrls => photos.map((photo) => photo.url).toList();
}

class GroupStopPhoto {
  const GroupStopPhoto({required this.id, required this.url, this.uploadedAt});

  final String id;
  final String url;
  final DateTime? uploadedAt;

  factory GroupStopPhoto.fromJson(Map<String, dynamic> json) => GroupStopPhoto(
    id: json['id']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    uploadedAt: DateTime.tryParse(json['uploadedAt']?.toString() ?? ''),
  );
}

/// Recipient information for a drop-off stop.
class GroupRecipient {
  final String name;
  final String phone;

  GroupRecipient({required this.name, required this.phone});

  factory GroupRecipient.fromJson(Map<String, dynamic> json) {
    return GroupRecipient(
      name: json['name'] as String,
      phone: json['phone'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'phone': phone};
  }
}

/// Quote from a driver for a group order.
/// Matches API: id, vehicleTypeId, transportAmount, helpersAmount, groupDiscountAmount, couponCode, couponDiscountAmount, amount, customerAmount, expiresAt, acceptedAt, status, recommended, stops[]
class GroupQuote {
  final String vehicleTypeId;
  final String transportAmount;
  final String helpersAmount;
  final String groupDiscountAmount;
  final String? couponCode;
  final String? couponDiscountAmount;
  final String amount;
  final String customerAmount;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final String status;
  final bool recommended;
  final List<GroupQuoteStop>? stops;

  GroupQuote({
    required this.vehicleTypeId,
    required this.transportAmount,
    required this.helpersAmount,
    required this.groupDiscountAmount,
    this.couponCode,
    this.couponDiscountAmount,
    required this.amount,
    required this.customerAmount,
    this.expiresAt,
    this.acceptedAt,
    required this.status,
    required this.recommended,
    this.stops,
  });

  factory GroupQuote.fromJson(Map<String, dynamic> json) {
    return GroupQuote(
      vehicleTypeId: json['vehicleTypeId']?.toString() ?? '',
      transportAmount: (json['transportAmount'] ?? '0').toString(),
      helpersAmount: (json['helpersAmount'] ?? '0').toString(),
      groupDiscountAmount: (json['groupDiscountAmount'] ?? '0').toString(),
      couponCode: json['couponCode'] as String?,
      couponDiscountAmount: json['couponDiscountAmount']?.toString(),
      amount: (json['amount'] ?? '0').toString(),
      customerAmount: (json['customerAmount'] ?? '0').toString(),
      expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? ''),
      acceptedAt: DateTime.tryParse(json['acceptedAt']?.toString() ?? ''),
      status: json['status']?.toString() ?? 'offered',
      recommended: json['recommended'] as bool? ?? false,
      stops: (json['stops'] as List?)
          ?.map((e) => GroupQuoteStop.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  bool get isAccepted => status == 'accepted';

  // Vehicle type name from catalog (populated by UI if available)
  String? vehicleTypeNameEn;
  String? vehicleTypeNameAr;
  String? vehicleTypeImageUrl;
}

/// Per-stop price breakdown in a quote.
class GroupQuoteStop {
  final String stopId;
  final String? quoteId;
  final String? transportAmount;
  final int? helpersCount;
  final String? helperFee;
  final String? helpersAmount;
  final String? groupDiscountAmount;
  final String? couponDiscountAmount;
  final String? amount;
  final String? customerAmount;

  GroupQuoteStop({
    required this.stopId,
    this.quoteId,
    this.transportAmount,
    this.helpersCount,
    this.helperFee,
    this.helpersAmount,
    this.groupDiscountAmount,
    this.couponDiscountAmount,
    this.amount,
    this.customerAmount,
  });

  factory GroupQuoteStop.fromJson(Map<String, dynamic> json) {
    return GroupQuoteStop(
      stopId: json['stopId']?.toString() ?? '',
      quoteId: json['quoteId']?.toString(),
      transportAmount: json['transportAmount']?.toString(),
      helpersCount: (json['helpersCount'] as num?)?.toInt(),
      helperFee: json['helperFee']?.toString(),
      helpersAmount: json['helpersAmount']?.toString(),
      groupDiscountAmount: json['groupDiscountAmount']?.toString(),
      couponDiscountAmount: json['couponDiscountAmount']?.toString(),
      amount: json['amount']?.toString(),
      customerAmount: json['customerAmount']?.toString(),
    );
  }
}

/// Full shipment group details.
class ShipmentGroup {
  final String id;
  final String status;
  final GroupPickup? pickup;
  final int? helpersCount;
  final String? pickupType;
  final DateTime? pickupWindowStart;
  final DateTime? pickupWindowEnd;
  final GroupDriver? driver;
  final GroupVehicle? vehicle;
  final bool canReview;
  final Map<String, dynamic>? myReview;
  final Map<String, dynamic>? chat;
  final List<GroupStop> stops;
  final List<GroupQuote> quotes;
  final GroupQuote? acceptedPrice;
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final List<GroupTimelineEntry> timeline;
  final String? groupDiscountAmount;

  ShipmentGroup({
    required this.id,
    required this.status,
    this.pickup,
    this.helpersCount,
    this.pickupType,
    this.pickupWindowStart,
    this.pickupWindowEnd,
    this.driver,
    this.vehicle,
    this.canReview = false,
    this.myReview,
    this.chat,
    required this.stops,
    required this.quotes,
    this.acceptedPrice,
    required this.createdAt,
    this.acceptedAt,
    required this.timeline,
    this.groupDiscountAmount,
  });

  factory ShipmentGroup.fromJson(Map<String, dynamic> json) {
    final group =
        (json['group'] as Map<String, dynamic>?) ??
        (json['shipmentGroup'] as Map<String, dynamic>?) ??
        json;

    return ShipmentGroup(
      id: group['id']?.toString() ?? '',
      status: group['status']?.toString() ?? 'draft',
      pickup: group['pickup'] != null
          ? GroupPickup.fromJson(group['pickup'] as Map<String, dynamic>)
          : null,
      helpersCount: (group['helpersCount'] as num?)?.toInt(),
      pickupType: group['pickupType']?.toString(),
      pickupWindowStart: DateTime.tryParse(
        group['pickupWindowStart']?.toString() ?? '',
      ),
      pickupWindowEnd: DateTime.tryParse(
        group['pickupWindowEnd']?.toString() ?? '',
      ),
      driver: group['driver'] is Map
          ? GroupDriver.fromJson(
              Map<String, dynamic>.from(group['driver'] as Map),
            )
          : null,
      vehicle: group['vehicle'] is Map
          ? GroupVehicle.fromJson(
              Map<String, dynamic>.from(group['vehicle'] as Map),
            )
          : null,
      canReview: group['canReview'] == true,
      myReview: group['myReview'] is Map
          ? Map<String, dynamic>.from(group['myReview'] as Map)
          : null,
      chat: group['chat'] is Map
          ? Map<String, dynamic>.from(group['chat'] as Map)
          : null,
      stops: (group['stops'] as List? ?? [])
          .map((e) => GroupStop.fromJson(e as Map<String, dynamic>))
          .toList(),
      quotes: (group['quotes'] as List? ?? [])
          .map((e) => GroupQuote.fromJson(e as Map<String, dynamic>))
          .toList(),
      acceptedPrice: group['acceptedPrice'] != null
          ? GroupQuote.fromJson(group['acceptedPrice'] as Map<String, dynamic>)
          : null,
      createdAt:
          DateTime.tryParse(group['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      acceptedAt: DateTime.tryParse(group['acceptedAt']?.toString() ?? ''),
      timeline: (group['timeline'] as List? ?? [])
          .map((e) => GroupTimelineEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      groupDiscountAmount: group['groupDiscountAmount']?.toString(),
    );
  }

  bool get isEditable => status == 'draft';
  bool get isCancellable => status != 'delivered' && status != 'cancelled';
  bool get canTrack => status == 'in_progress' || status == 'driver_assigned';
}

class GroupDriver {
  final String id;
  final String name;
  final String? phone;

  const GroupDriver({required this.id, required this.name, this.phone});

  factory GroupDriver.fromJson(Map<String, dynamic> json) => GroupDriver(
    id: json['id']?.toString() ?? '',
    name: (json['name'] ?? json['fullName'] ?? '').toString(),
    phone: json['phone']?.toString(),
  );
}

class GroupVehicle {
  final String? vehicleTypeId;
  final String? plateNumber;
  final String? make;
  final String? model;
  final String? color;

  const GroupVehicle({
    this.vehicleTypeId,
    this.plateNumber,
    this.make,
    this.model,
    this.color,
  });

  factory GroupVehicle.fromJson(Map<String, dynamic> json) => GroupVehicle(
    vehicleTypeId: json['vehicleTypeId']?.toString(),
    plateNumber: json['plateNumber']?.toString(),
    make: json['make']?.toString(),
    model: json['model']?.toString(),
    color: json['color']?.toString(),
  );
}

/// Per-stop trip information when a driver is assigned.
class GroupTrip {
  final String id;
  final String status;
  final String? driverName;
  final String? driverPhone;
  final String? vehicleTypeId;
  final String? plateNumber;

  GroupTrip({
    required this.id,
    required this.status,
    this.driverName,
    this.driverPhone,
    this.vehicleTypeId,
    this.plateNumber,
  });

  factory GroupTrip.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'] as Map<String, dynamic>?;
    final vehicle = json['vehicle'] as Map<String, dynamic>?;
    return GroupTrip(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      driverName: driver?['name']?.toString(),
      driverPhone: driver?['phone']?.toString(),
      vehicleTypeId: vehicle?['vehicleTypeId']?.toString(),
      plateNumber: vehicle?['plateNumber']?.toString(),
    );
  }
}

/// Timeline entry for group order status changes.
class GroupTimelineEntry {
  final String from;
  final String to;
  final String? reason;
  final String by;
  final DateTime at;

  GroupTimelineEntry({
    required this.from,
    required this.to,
    this.reason,
    required this.by,
    required this.at,
  });

  factory GroupTimelineEntry.fromJson(Map<String, dynamic> json) {
    return GroupTimelineEntry(
      from: json['from'] as String,
      to: json['to'] as String,
      reason: json['reason'] as String?,
      by: json['by'] as String,
      at: DateTime.parse(json['at'] as String),
    );
  }
}

/// Cancellation preview response.
class CancellationPreview {
  final bool willBeCancelled;
  final String cancellationFee;
  final String? cancellationReason;
  final String? penaltyAmount;

  CancellationPreview({
    required this.willBeCancelled,
    required this.cancellationFee,
    this.cancellationReason,
    this.penaltyAmount,
  });

  factory CancellationPreview.fromJson(Map<String, dynamic> json) {
    return CancellationPreview(
      willBeCancelled: json['willBeCancelled'] as bool? ?? false,
      cancellationFee: json['cancellationFee'] as String? ?? '0.00',
      cancellationReason: json['cancellationReason'] as String?,
      penaltyAmount: json['penaltyAmount'] as String?,
    );
  }
}

/// Cancellation result response.
class CancellationResult {
  final bool success;
  final String message;
  final ShipmentGroupListItem? group;
  final String? feeCharged;

  CancellationResult({
    required this.success,
    required this.message,
    this.group,
    this.feeCharged,
  });

  factory CancellationResult.fromJson(Map<String, dynamic> json) {
    return CancellationResult(
      success: json['success'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      group: json['group'] != null
          ? ShipmentGroupListItem.fromJson(
              json['group'] as Map<String, dynamic>,
            )
          : null,
      feeCharged:
          json['feeCharged'] as String? ?? json['cancellationFee'] as String?,
    );
  }
}

/// Tracking data for an active group order.
class GroupTracking {
  final String status;
  final String? signal;
  final GroupLocation? driverLocation;
  final List<GroupStopTracking> stops;

  GroupTracking({
    required this.status,
    this.signal,
    this.driverLocation,
    required this.stops,
  });

  factory GroupTracking.fromJson(Map<String, dynamic> json) {
    final tracking = json['tracking'] is Map
        ? Map<String, dynamic>.from(json['tracking'] as Map)
        : json;
    return GroupTracking(
      status: tracking['status']?.toString() ?? 'unknown',
      signal: tracking['signal'] as String?,
      driverLocation: tracking['driverLocation'] is Map
          ? GroupLocation.fromJson(
              Map<String, dynamic>.from(tracking['driverLocation'] as Map),
            )
          : null,
      stops: (tracking['stops'] as List? ?? [])
          .map((e) => GroupStopTracking.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Location data for tracking.
class GroupLocation {
  final double latitude;
  final double longitude;
  final double? accuracyM;
  final DateTime? recordedAt;

  GroupLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyM,
    this.recordedAt,
  });

  factory GroupLocation.fromJson(Map<String, dynamic> json) {
    return GroupLocation(
      latitude:
          (json['lat'] as num?)?.toDouble() ??
          (json['latitude'] as num?)?.toDouble() ??
          0.0,
      longitude:
          (json['lng'] as num?)?.toDouble() ??
          (json['longitude'] as num?)?.toDouble() ??
          0.0,
      accuracyM: (json['accuracyM'] as num?)?.toDouble(),
      recordedAt: DateTime.tryParse(json['recordedAt']?.toString() ?? ''),
    );
  }
}

/// Stop tracking information.
class GroupStopTracking {
  final String stopId;
  final String? address;
  final String status;
  final int order;
  final String? tripId;
  final String? tripStatus;
  final String? nextStop;
  final int? distanceToNextStopM;

  GroupStopTracking({
    required this.stopId,
    this.address,
    required this.status,
    required this.order,
    this.tripId,
    this.tripStatus,
    this.nextStop,
    this.distanceToNextStopM,
  });

  factory GroupStopTracking.fromJson(Map<String, dynamic> json) {
    return GroupStopTracking(
      stopId: (json['stopId'] ?? json['id'] ?? json['shipmentId']).toString(),
      address: json['address']?.toString(),
      status: json['status']?.toString() ?? 'unknown',
      order: json['order'] as int? ?? 1,
      tripId: json['tripId'] as String?,
      tripStatus: json['tripStatus'] as String?,
      nextStop: json['nextStop'] as String?,
      distanceToNextStopM: json['distanceToNextStopM'] as int?,
    );
  }
}
