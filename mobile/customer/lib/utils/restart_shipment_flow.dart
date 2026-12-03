import 'package:flutter/material.dart';
import 'package:main/pages/cargo_category_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/shipment_service.dart';

Future<void> restartShipmentFlowFromFirstStep(
  BuildContext context, {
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
