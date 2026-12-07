import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:main/pages/cargo_category_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/models/shipment.dart';

Future<void> restartShipmentFlowFromFirstStep(
  BuildContext context, {
  Shipment? shipment,
  void Function(String message)? onCatalogError,
}) async {
  final navigator = Navigator.of(context);
  final homeState = HomeScreenState.instance;
  final homeRoute =
      homeState == null ? null : ModalRoute.of(homeState.context);
  try {
    final catalog = await ShipmentService().getCatalog();
    if (!context.mounted) return;
    final draft = CargoOrderDraft()..catalog = catalog;

    // Populate draft with existing shipment data if editing
    if (shipment != null) {
      _populateDraftFromShipment(draft, shipment, catalog);
    }

    if (homeRoute != null) {
      navigator.popUntil((route) => route == homeRoute);
    }
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => CargoCategoryPage(draft: draft),
      ),
    );
  } catch (_) {
    onCatalogError?.call(
      'Failed to load the cargo catalog. Please try again.',
    );
  }
}

void _populateDraftFromShipment(
  CargoOrderDraft draft,
  Shipment shipment,
  ShipmentCatalog catalog,
) {
  // Core cargo info
  draft.categoryId = shipment.cargoCategoryId;
  draft.sizeOptionId = shipment.sizeOptionId;
  draft.cargoDescription = shipment.cargoDescription ?? '';
  draft.itemCount = shipment.itemCount ?? 1;
  draft.isFragile = shipment.isFragile ?? false;
  draft.weightKg = shipment.weightKg;
  draft.helpersCount = shipment.helpersCount ?? 0;

  // Pickup info
  if (shipment.pickup != null) {
    draft.pickupAddress = shipment.pickup!.address;
    draft.pickupLatitude = shipment.pickup!.latitude;
    draft.pickupLongitude = shipment.pickup!.longitude;
    draft.pickupNotes = shipment.pickup!.notes ?? '';
  }

  // Drop-off info
  if (shipment.dropoff != null) {
    draft.dropoffAddress = shipment.dropoff!.address;
    draft.dropoffLatitude = shipment.dropoff!.latitude;
    draft.dropoffLongitude = shipment.dropoff!.longitude;
    draft.dropoffNotes = shipment.dropoff!.notes ?? '';
  }

  // Pickup type and scheduling
  draft.pickupType = shipment.pickupType ?? 'now';
  draft.scheduledAt = shipment.pickupWindowStart ?? shipment.pickupAt;

  // Vehicle and payment
  draft.requestedVehicleTypeId = shipment.requestedVehicleTypeId;
  draft.paymentMethod = shipment.paymentMethod;
  draft.farePaidBy = shipment.farePaidBy ?? 'sender';
  draft.recipientName = shipment.recipientName ?? '';
  draft.recipientPhone = shipment.recipientPhone ?? '';

  // Store the shipment reference for potential updates
  draft.shipment = shipment;

  // Preserve photos from the existing shipment
  // ShipmentPhoto has url/id; copy as CargoPhotoDraft keeping the photo reference
  if (shipment.photos.isNotEmpty) {
    for (final photo in shipment.photos) {
      draft.photos.add(CargoPhotoDraft(
        bytes: Uint8List(0),
        contentType: 'image/jpeg',
        fileName: photo.url,
      ));
    }
  }

  // Find category name from catalog
  if (draft.categoryId != null) {
    final category = catalog.activeCategories
        .where((c) => c.id == draft.categoryId)
        .firstOrNull;
    if (category != null) {
      draft.category = category.displayName('en');
    }
  }

  // Find size option name from catalog
  if (draft.sizeOptionId != null && draft.categoryId != null) {
    final category = catalog.activeCategories
        .where((c) => c.id == draft.categoryId)
        .firstOrNull;
    if (category != null) {
      final sizeOption = category.activeSizes
          .where((s) => s.id == draft.sizeOptionId)
          .firstOrNull;
      if (sizeOption != null) {
        draft.size = sizeOption.displayName('en');
      }
    }
  }
}
