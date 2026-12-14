/// Exception thrown when a shipment group API call fails.
/// Preserves the backend error structure exactly as returned.
class ShipmentGroupException implements Exception {
  final String code;
  final String message;
  final String? field;
  final int? statusCode;
  final Map<String, dynamic>? details;

  ShipmentGroupException({
    required this.code,
    required this.message,
    this.field,
    this.statusCode,
    this.details,
  });

  factory ShipmentGroupException.fromJson(Map<String, dynamic> json, {int? statusCode}) {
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
  String toString() => 'ShipmentGroupException(code: $code, message: $message, field: $field, statusCode: $statusCode)';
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
  final String? totalAmount;
  final DateTime? createdAt;
  final String? nextStop;
  final String? driverName;
  final String? driverPhone;

  ShipmentGroupListItem({
    required this.id,
    required this.status,
    this.pickupAddress,
    this.stopsCount,
    this.totalAmount,
    this.createdAt,
    this.nextStop,
    this.driverName,
    this.driverPhone,
  });

  factory ShipmentGroupListItem.fromJson(Map<String, dynamic> json) {
    return ShipmentGroupListItem(
      id: json['id'] as String,
      status: json['status'] as String,
      pickupAddress: json['pickupAddress'] as String?,
      stopsCount: json['stopsCount'] as int?,
      totalAmount: json['totalAmount'] as String?,
      createdAt: json['createdAt'] != null ? DateTime.parse(json['createdAt'] as String) : null,
      nextStop: json['nextStop'] as String?,
      driverName: json['driverName'] as String?,
      driverPhone: json['driverPhone'] as String?,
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
      latitude: (json['lat'] as num?)?.toDouble() ?? (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['lng'] as num?)?.toDouble() ?? (json['longitude'] as num?)?.toDouble() ?? 0.0,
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
/// Matches API: address, lat, lng, notes, sequence, cargoCategoryId, sizeOptionId, cargoDescription, itemCount, isFragile, weightKg, paymentMethod, farePaidBy, recipient (name, phone), deliveryCode, status, photos, routeDistanceM, routeDurationS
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
  final int sequence;
  final String? routeDistanceM;
  final String? routeDurationS;
  final String? paymentMethod;
  final String? farePaidBy;
  final GroupRecipient? recipient;
  final String? deliveryCode;
  final String? status;
  final List<String>? photos;
  final String? cargoCategoryId;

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
    required this.sequence,
    this.routeDistanceM,
    this.routeDurationS,
    this.paymentMethod,
    this.farePaidBy,
    this.recipient,
    this.deliveryCode,
    this.status,
    this.photos,
    this.cargoCategoryId,
  });

  factory GroupStop.fromJson(Map<String, dynamic> json) {
    final dropoff = json['dropoff'] as Map<String, dynamic>? ?? json;
    return GroupStop(
      id: json['id'] as String?,
      address: dropoff['address'] as String,
      latitude: (dropoff['lat'] as num?)?.toDouble() ?? (dropoff['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (dropoff['lng'] as num?)?.toDouble() ?? (dropoff['longitude'] as num?)?.toDouble() ?? 0.0,
      notes: dropoff['notes'] as String?,
      cargoDescription: json['cargoDescription'] as String? ?? dropoff['cargoDescription'] as String?,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? (dropoff['itemCount'] as num?)?.toInt(),
      sizeOptionId: json['sizeOptionId'] as String? ?? dropoff['sizeOptionId'] as String?,
      isFragile: json['isFragile'] as bool? ?? dropoff['isFragile'] as bool?,
      weightKg: (json['weightKg'] as num?)?.toDouble() ?? (dropoff['weightKg'] as num?)?.toDouble(),
      sequence: json['sequence'] as int? ?? json['order'] as int? ?? 1,
      routeDistanceM: json['routeDistanceM'] as String?,
      routeDurationS: json['routeDurationS'] as String?,
      // Backend sends these at root level (per shipmentFields in shipments.js and STOP_KEYS in groups.js)
      paymentMethod: json['paymentMethod'] as String? ?? dropoff['paymentMethod'] as String?,
      farePaidBy: json['farePaidBy'] as String? ?? dropoff['farePaidBy'] as String?,
      recipient: json['recipient'] != null
          ? GroupRecipient.fromJson(json['recipient'] as Map<String, dynamic>)
          : (dropoff['recipient'] != null
              ? GroupRecipient.fromJson(dropoff['recipient'] as Map<String, dynamic>)
              : null),
      deliveryCode: dropoff['deliveryCode'] as String?,
      status: json['status'] as String?,
      photos: (json['photos'] as List?)?.map((e) => e as String).toList(),
      cargoCategoryId: json['cargoCategoryId'] as String? ?? dropoff['cargoCategoryId'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> dropoff = {
      'address': address,
      'lat': latitude,
      'lng': longitude,
      if (notes != null) 'notes': notes,
    };
    final Map<String, dynamic> json = {
      if (id != null) 'id': id,
      'dropoff': dropoff,
      if (routeDistanceM != null) 'routeDistanceM': routeDistanceM,
      if (routeDurationS != null) 'routeDurationS': routeDurationS,
    };
    // Backend expects these fields at root level (per shipmentFields in shipments.js and STOP_KEYS in groups.js)
    if (cargoCategoryId != null) json['cargoCategoryId'] = cargoCategoryId;
    if (sizeOptionId != null) json['sizeOptionId'] = sizeOptionId;
    if (cargoDescription != null) json['cargoDescription'] = cargoDescription;
    if (itemCount != null) json['itemCount'] = itemCount;
    if (isFragile != null) json['isFragile'] = isFragile;
    if (weightKg != null) json['weightKg'] = weightKg;
    if (paymentMethod != null) json['paymentMethod'] = paymentMethod;
    if (farePaidBy != null) json['farePaidBy'] = farePaidBy;
    // recipient field is not supported by backend (INVALID_INPUT: recipient is not a known field)
    // deliveryCode is not in STOP_KEYS, keep it out for now
    return json;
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
    int? sequence,
    String? routeDistanceM,
    String? routeDurationS,
    String? paymentMethod,
    String? farePaidBy,
    GroupRecipient? recipient,
    String? deliveryCode,
    String? status,
    List<String>? photos,
    String? cargoCategoryId,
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
      sequence: sequence ?? this.sequence,
      routeDistanceM: routeDistanceM ?? this.routeDistanceM,
      routeDurationS: routeDurationS ?? this.routeDurationS,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      farePaidBy: farePaidBy ?? this.farePaidBy,
      recipient: recipient ?? this.recipient,
      deliveryCode: deliveryCode ?? this.deliveryCode,
      status: status ?? this.status,
      photos: photos ?? this.photos,
      cargoCategoryId: cargoCategoryId ?? this.cargoCategoryId,
    );
  }

  List<String> get photoUrls => photos ?? [];
}

/// Recipient information for a drop-off stop.
class GroupRecipient {
  final String name;
  final String phone;

  GroupRecipient({
    required this.name,
    required this.phone,
  });

  factory GroupRecipient.fromJson(Map<String, dynamic> json) {
    return GroupRecipient(
      name: json['name'] as String,
      phone: json['phone'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'phone': phone,
    };
  }
}

/// Quote from a driver for a group order.
/// Matches API: id, vehicleTypeId, transportAmount, helpersAmount, groupDiscountAmount, couponCode, couponDiscountAmount, amount, customerAmount, expiresAt, acceptedAt, status, recommended, stops[]
class GroupQuote {
  final String id;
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
    required this.id,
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
      id: json['id'] as String,
      vehicleTypeId: json['vehicleTypeId'] as String,
      transportAmount: json['transportAmount'] as String,
      helpersAmount: json['helpersAmount'] as String,
      groupDiscountAmount: json['groupDiscountAmount'] as String,
      couponCode: json['couponCode'] as String?,
      couponDiscountAmount: json['couponDiscountAmount'] as String?,
      amount: json['amount'] as String,
      customerAmount: json['customerAmount'] as String,
      expiresAt: json['expiresAt'] != null ? DateTime.parse(json['expiresAt'] as String) : null,
      acceptedAt: json['acceptedAt'] != null ? DateTime.parse(json['acceptedAt'] as String) : null,
      status: json['status'] as String,
      recommended: json['recommended'] as bool? ?? false,
      stops: (json['stops'] as List?)?.map((e) => GroupQuoteStop.fromJson(e as Map<String, dynamic>)).toList(),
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
  final String transportAmount;
  final String helpersAmount;
  final String amount;

  GroupQuoteStop({
    required this.stopId,
    required this.transportAmount,
    required this.helpersAmount,
    required this.amount,
  });

  factory GroupQuoteStop.fromJson(Map<String, dynamic> json) {
    return GroupQuoteStop(
      stopId: json['stopId'] as String,
      transportAmount: json['transportAmount'] as String,
      helpersAmount: json['helpersAmount'] as String,
      amount: json['amount'] as String,
    );
  }
}

/// Full shipment group details.
/// Matches API response: id, status, pickup, stops, quotes, acceptedPrice, createdAt, acceptedAt, trip, timeline, groupDiscountAmount
class ShipmentGroup {
  final String id;
  final String status;
  final GroupPickup? pickup;
  final List<GroupStop> stops;
  final List<GroupQuote> quotes;
  final GroupQuote? acceptedPrice;
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final GroupTrip? trip;
  final List<GroupTimelineEntry> timeline;
  final String? groupDiscountAmount;

  ShipmentGroup({
    required this.id,
    required this.status,
    this.pickup,
    required this.stops,
    required this.quotes,
    this.acceptedPrice,
    required this.createdAt,
    this.acceptedAt,
    this.trip,
    required this.timeline,
    this.groupDiscountAmount,
  });

  factory ShipmentGroup.fromJson(Map<String, dynamic> json) {
    final group = (json['group'] as Map<String, dynamic>?) ??
        (json['shipmentGroup'] as Map<String, dynamic>?) ??
        json;

    return ShipmentGroup(
      id: group['id'] as String,
      status: group['status'] as String,
      pickup: group['pickup'] != null ? GroupPickup.fromJson(group['pickup'] as Map<String, dynamic>) : null,
      stops: (group['stops'] as List? ?? [])
          .map((e) => GroupStop.fromJson(e as Map<String, dynamic>))
          .toList(),
      quotes: (group['quotes'] as List? ?? [])
          .map((e) => GroupQuote.fromJson(e as Map<String, dynamic>))
          .toList(),
      acceptedPrice: group['acceptedPrice'] != null ? GroupQuote.fromJson(group['acceptedPrice'] as Map<String, dynamic>) : null,
      createdAt: group['createdAt'] != null
          ? DateTime.parse(group['createdAt'] as String)
          : (group['created_at'] != null
              ? DateTime.parse(group['created_at'] as String)
              : DateTime.now()),
      acceptedAt: group['acceptedAt'] != null
          ? DateTime.parse(group['acceptedAt'] as String)
          : (group['accepted_at'] != null
              ? DateTime.parse(group['accepted_at'] as String)
              : null),
      trip: group['trip'] != null ? GroupTrip.fromJson(group['trip'] as Map<String, dynamic>) : null,
      timeline: (group['timeline'] as List? ?? [])
          .map((e) => GroupTimelineEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      groupDiscountAmount: group['groupDiscountAmount'] as String?,
    );
  }

  bool get isEditable => status == 'draft';
  bool get isCancellable => status != 'delivered' && status != 'cancelled';
  bool get canTrack => status == 'in_progress' || status == 'loaded' || status == 'driver_assigned';
}

/// Trip information when a driver is assigned.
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
    return GroupTrip(
      id: json['id'] as String,
      status: json['status'] as String,
      driverName: json['driverName'] as String?,
      driverPhone: json['driverPhone'] as String?,
      vehicleTypeId: json['vehicleTypeId'] as String?,
      plateNumber: json['plateNumber'] as String?,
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
      group: json['group'] != null ? ShipmentGroupListItem.fromJson(json['group'] as Map<String, dynamic>) : null,
      feeCharged: json['feeCharged'] as String? ?? json['cancellationFee'] as String?,
    );
  }
}

/// Tracking data for an active group order.
/// Matches API: groupStatus, tripId, tripStatus, signal, nextStop, driverLocation, driverAccuracyM, distanceToNextStopM, stops[]
class GroupTracking {
  final String groupStatus;
  final String? tripId;
  final String? tripStatus;
  final String? signal;
  final String? nextStop;
  final GroupLocation? driverLocation;
  final double? driverAccuracyM;
  final int? distanceToNextStopM;
  final List<GroupStopTracking> stops;

  GroupTracking({
    required this.groupStatus,
    this.tripId,
    this.tripStatus,
    this.signal,
    this.nextStop,
    this.driverLocation,
    this.driverAccuracyM,
    this.distanceToNextStopM,
    required this.stops,
  });

  factory GroupTracking.fromJson(Map<String, dynamic> json) {
    final tracking = json['tracking'] ?? json;
    return GroupTracking(
      groupStatus: tracking['groupStatus'] as String,
      tripId: tracking['tripId'] as String?,
      tripStatus: tracking['tripStatus'] as String?,
      signal: tracking['signal'] as String?,
      nextStop: tracking['nextStop'] as String?,
      driverLocation: tracking['driverLocation'] != null ? GroupLocation.fromJson(tracking['driverLocation'] as Map<String, dynamic>) : null,
      driverAccuracyM: (tracking['driverAccuracyM'] as num?)?.toDouble(),
      distanceToNextStopM: tracking['distanceToNextStopM'] as int?,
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
  final String address;

  GroupLocation({
    required this.latitude,
    required this.longitude,
    required this.address,
  });

  factory GroupLocation.fromJson(Map<String, dynamic> json) {
    return GroupLocation(
      latitude: (json['lat'] as num?)?.toDouble() ?? (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['lng'] as num?)?.toDouble() ?? (json['longitude'] as num?)?.toDouble() ?? 0.0,
      address: json['address'] as String? ?? '',
    );
  }
}

/// Stop tracking information.
/// Matches API: id, address, status, order, tripId, tripStatus, nextStop, distanceToNextStopM
class GroupStopTracking {
  final String id;
  final String address;
  final String status;
  final int order;
  final String? tripId;
  final String? tripStatus;
  final String? nextStop;
  final int? distanceToNextStopM;

  GroupStopTracking({
    required this.id,
    required this.address,
    required this.status,
    required this.order,
    this.tripId,
    this.tripStatus,
    this.nextStop,
    this.distanceToNextStopM,
  });

  factory GroupStopTracking.fromJson(Map<String, dynamic> json) {
    return GroupStopTracking(
      id: json['id'] as String,
      address: json['address'] as String,
      status: json['status'] as String,
      order: json['order'] as int? ?? 1,
      tripId: json['tripId'] as String?,
      tripStatus: json['tripStatus'] as String?,
      nextStop: json['nextStop'] as String?,
      distanceToNextStopM: json['distanceToNextStopM'] as int?,
    );
  }
}