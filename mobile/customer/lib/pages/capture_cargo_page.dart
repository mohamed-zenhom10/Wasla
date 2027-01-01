import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment.dart';
import 'package:main/pages/ai_estimating_page.dart';
import 'package:main/pages/cargo_category_page.dart';
import 'package:main/pages/vehicle_small_page.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/cargo_image_analysis_service.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

const int _maxCargoPhotoBytes = 5 * 1024 * 1024;
const int _maxCargoPhotoDimension = 1600;
const int _cargoPhotoQuality = 85;

Uint8List? _compressCargoPhotoBytesSync(List<int> input, String contentType) {
  try {
    final decoded = image.decodeImage(Uint8List.fromList(input));
    if (decoded == null) {
      return null;
    }
    var resized = decoded;
    final longestSide = decoded.width >= decoded.height
        ? decoded.width
        : decoded.height;
    if (longestSide > _maxCargoPhotoDimension) {
      final scale = _maxCargoPhotoDimension / longestSide;
      resized = image.resize(
        decoded,
        width: (decoded.width * scale).round(),
        height: (decoded.height * scale).round(),
      );
    }
    if (contentType == 'image/png') {
      return image.encodePng(resized);
    }
    if (contentType == 'image/jpeg') {
      return image.encodeJpg(resized, quality: _cargoPhotoQuality);
    }
    return Uint8List.fromList(input);
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _compressCargoPhotoBytesAsync(
  Uint8List bytes,
  String contentType,
) async {
  return _compressCargoPhotoBytesSync(bytes, contentType);
}

class CaptureCargoPage extends StatefulWidget {
  const CaptureCargoPage({super.key, required this.draft});

  final CargoOrderDraft draft;

  @override
  State<CaptureCargoPage> createState() => _CaptureCargoPageState();
}

class _CaptureCargoPageState extends State<CaptureCargoPage> {
  final _picker = ImagePicker();
  final _service = ShipmentService();
  bool _isSubmitting = false;
  bool _isAnalyzing = false;
  String? _errorMessage;
  String? _errorField;

  int get _photoCount =>
      (widget.draft.shipment?.photos.length ?? 0) + widget.draft.photos.length;

  // Fixed when the page opens: the AI fills the category while it is open.
  late final bool _isAiPreflight;

  @override
  void initState() {
    super.initState();
    _isAiPreflight =
        widget.draft.useAiEstimate && widget.draft.categoryId == null;
  }

  /// The catalog turns the category the AI picked into one we can select.
  Future<void> _ensureCatalog() async {
    if (widget.draft.catalog != null) return;
    try {
      widget.draft.catalog = await _service.getCatalog().timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      // The estimate still works; the customer picks the category.
    }
  }

  Future<void> _analyzeCargoPhoto() async {
    if (_isAnalyzing ||
        widget.draft.photos.isEmpty ||
        widget.draft.aiProducts.isNotEmpty) {
      return;
    }
    setState(() {
      _isAnalyzing = true;
      _errorMessage = null;
      _errorField = null;
    });
    try {
      final photo = widget.draft.photos.first;
      final service = CargoImageAnalysisService();
      final catalogReady = _ensureCatalog();
      await LanguageService.load();
      final analysis = await service.analyze(
        imageBytes: photo.bytes,
        contentType: photo.contentType,
        categories: widget.draft.catalog?.activeCategories ?? const [],
      );
      await catalogReady;
      if (!mounted) return;
      widget.draft.applyAiAnalysis(analysis);
      setState(() {});
    } on CargoAnalysisException catch (error) {
      _showError('${error.message} (${error.code})', field: 'photos');
    } on AuthenticatedApiException catch (error) {
      _showError(
        'Cargo image analysis failed: ${error.message}',
        field: 'photos',
      );
    } on TimeoutException catch (error) {
      final timeoutSeconds = error.duration?.inSeconds ?? 30;
      _showError(
        'Cargo image analysis timed out after $timeoutSeconds seconds. Please try again.',
        field: 'photos',
      );
    } catch (error) {
      _showError('Cargo image analysis failed. $error', field: 'photos');
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _capturePhoto({
    int? replaceIndex,
    ImageSource source = ImageSource.camera,
  }) async {
    if (_photoCount >= 10 && replaceIndex == null) {
      _showError('A shipment can have up to 10 photos.', field: 'photos');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: _cargoPhotoQuality,
        maxWidth: _maxCargoPhotoDimension.toDouble(),
        maxHeight: _maxCargoPhotoDimension.toDouble(),
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      final contentType = _contentType(file, bytes);
      if (contentType == null) {
        _showError(
          'This image format is not supported. Use JPEG, PNG, or WebP.',
          field: 'photos',
        );
        return;
      }
      final compressedBytes = await _compressCargoPhotoBytesAsync(
        Uint8List.fromList(bytes),
        contentType,
      );
      if (compressedBytes == null) {
        _showError(
          'This image could not be processed. Please use a valid JPEG, PNG, or WebP image.',
          field: 'photos',
        );
        return;
      }
      if (compressedBytes.isEmpty ||
          compressedBytes.length > _maxCargoPhotoBytes) {
        _showError('Each photo must be smaller than 5 MB.', field: 'photos');
        return;
      }
      final photo = CargoPhotoDraft(
        bytes: compressedBytes,
        contentType: contentType,
        fileName: file.name,
      );
      setState(() {
        if (replaceIndex == null) {
          widget.draft.photos.add(photo);
        } else {
          if (replaceIndex == 0) {
            widget.draft.clearAiEstimate(clearCategory: _isAiPreflight);
          }
          widget.draft.photos[replaceIndex] = photo;
        }
        _errorMessage = null;
        _errorField = null;
      });
      if (_isAiPreflight &&
          (replaceIndex == 0 ||
              (replaceIndex == null && widget.draft.photos.length == 1))) {
        await _analyzeCargoPhoto();
      }
    } on PlatformException catch (error) {
      final denied = error.code.toLowerCase().contains('permission');
      final sourceLabel = source == ImageSource.camera ? 'camera' : 'gallery';
      final actionLabel = source == ImageSource.camera
          ? 'take a cargo photo'
          : 'choose a cargo photo';
      _showError(
        denied
            ? 'The $sourceLabel permission was denied. Allow $sourceLabel access in device settings to $actionLabel.'
            : 'The $sourceLabel could not be opened. ${error.message}',
        field: 'photos',
      );
    } catch (error) {
      _showError('The photo could not be read. $error', field: 'photos');
    }
  }

  String? _contentType(XFile file, Uint8List bytes) {
    final mime = file.mimeType?.toLowerCase();
    if (mime == 'image/jpg') return 'image/jpeg';
    if (const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime)) {
      return mime;
    }
    final name = file.name.toLowerCase();
    if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'image/jpeg';
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  Future<void> _createAndRequestQuotes() async {
    if (_isSubmitting) return;
    if (widget.draft.stops.isNotEmpty) {
      _showError(
        'The shipment API does not accept additional stops. Remove the extra stops before creating this shipment.',
        field: 'stops',
      );
      return;
    }
    if (widget.draft.photos.isEmpty &&
        (widget.draft.shipment?.photos.isEmpty ?? true)) {
      _showError(
        'Capture at least one cargo photo to continue.',
        field: 'photos',
      );
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _errorField = null;
    });
    try {
      final existingShipment = widget.draft.shipment;
      late Shipment shipment;
      if (existingShipment == null) {
        final catalog = widget.draft.catalog;
        final categoryId = widget.draft.categoryId;
        if (catalog == null || categoryId == null) {
          throw const ShipmentApiException(
            code: 'INVALID_INPUT',
            field: 'cargoCategoryId',
            message: 'Select a cargo category from the catalog.',
          );
        }
        final pickupLatitude = widget.draft.pickupLatitude;
        final pickupLongitude = widget.draft.pickupLongitude;
        final dropoffLatitude = widget.draft.dropoffLatitude;
        final dropoffLongitude = widget.draft.dropoffLongitude;
        if (pickupLatitude == null ||
            pickupLongitude == null ||
            dropoffLatitude == null ||
            dropoffLongitude == null) {
          throw const ShipmentApiException(
            code: 'INVALID_INPUT',
            field: 'pickup',
            message: 'Select pickup and drop-off points on the map.',
          );
        }
        shipment = await _service.createDraft(
          catalog: catalog,
          cargoCategoryId: categoryId,
          sizeOptionId: widget.draft.sizeOptionId,
          cargoDescription: widget.draft.descriptionForShipment,
          itemCount: widget.draft.itemCount,
          isFragile: widget.draft.isFragile,
          weightKg: widget.draft.weightKg,
          helpersCount: widget.draft.helpersCount,
          pickup: ShipmentLocation(
            address: widget.draft.pickup,
            latitude: pickupLatitude,
            longitude: pickupLongitude,
            notes: widget.draft.pickupNotes.isEmpty
                ? null
                : widget.draft.pickupNotes,
          ),
          dropoff: ShipmentLocation(
            address: widget.draft.destination,
            latitude: dropoffLatitude,
            longitude: dropoffLongitude,
            notes: widget.draft.dropoffNotes.isEmpty
                ? null
                : widget.draft.dropoffNotes,
          ),
          pickupType: widget.draft.pickupType,
          pickupAt: widget.draft.scheduledAt,
          paymentMethod: widget.draft.paymentMethod,
          farePaidBy: widget.draft.farePaidBy,
          recipientName: widget.draft.recipientName,
          recipientPhone: widget.draft.recipientPhone,
        );
        widget.draft.shipment = shipment;
      } else {
        shipment = existingShipment;
        final changes = _draftChanges(shipment);
        if (changes.isNotEmpty) {
          shipment = await _service.updateDraft(shipment, changes);
          widget.draft.shipment = shipment;
        }
      }
      while (widget.draft.photos.isNotEmpty) {
        final photo = widget.draft.photos.first;
        shipment = await _service.uploadPhoto(
          shipment: shipment,
          bytes: photo.bytes,
          contentType: photo.contentType,
        );
        widget.draft.shipment = shipment;
        widget.draft.photos.removeAt(0);
        if (mounted) setState(() {});
      }

      shipment = await _service.requestQuotes(shipment);
      widget.draft.shipment = shipment;
      if (!mounted) return;
      final nextPage = widget.draft.useAiEstimate
          ? AiEstimatingPage(draft: widget.draft)
          : VehiclesSmallPage(draft: widget.draft);
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => nextPage));
    } on ShipmentApiException catch (error) {
      final message = error.code == 'WALLET_NEGATIVE'
          ? 'Your wallet balance is negative. Top up your wallet before requesting a shipment.'
          : error.code == 'WALLET_TOO_LOW'
          ? 'The wallet balance is too low for this shipment. Top up your wallet or choose cash for the recipient to pay.'
          : error.message;
      widget.draft.fieldErrors[error.field ?? 'shipment'] = message;
      _showError(message, field: error.field);
    } on TimeoutException catch (error) {
      final timeoutSeconds = error.duration?.inSeconds ?? 30;
      _showError(
        'The shipment could not be saved. The request timed out after $timeoutSeconds seconds. Please retry.',
        field: 'shipment',
      );
    } catch (error) {
      _showError('The shipment could not be saved. $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _continueWithAiEstimate() {
    if (widget.draft.aiProducts.isEmpty) {
      _showError('Analyze a cargo photo before continuing.', field: 'photos');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CargoCategoryPage(draft: widget.draft),
      ),
    );
  }

  Map<String, dynamic> _draftChanges(Shipment shipment) {
    final draft = widget.draft;
    final changes = <String, dynamic>{};
    if (draft.categoryId != shipment.cargoCategoryId) {
      changes['cargoCategoryId'] = draft.categoryId;
    }
    if (draft.sizeOptionId != shipment.sizeOptionId) {
      changes['sizeOptionId'] = draft.sizeOptionId;
    }
    if (draft.descriptionForShipment != (shipment.cargoDescription ?? '')) {
      changes['cargoDescription'] = draft.descriptionForShipment;
    }
    final existingItemCount = shipment.itemCount;
    if (existingItemCount == null || draft.itemCount != existingItemCount) {
      changes['itemCount'] = draft.itemCount;
    }
    if (draft.isFragile != (shipment.isFragile ?? false)) {
      changes['isFragile'] = draft.isFragile;
    }
    if (draft.weightKg != shipment.weightKg) {
      changes['weightKg'] = draft.weightKg;
    }
    if (draft.helpersCount != (shipment.helpersCount ?? 0)) {
      changes['helpersCount'] = draft.helpersCount;
    }
    if (draft.requestedVehicleTypeId != shipment.requestedVehicleTypeId) {
      changes['requestedVehicleTypeId'] = draft.requestedVehicleTypeId;
    }
    if (draft.pickup != shipment.pickup?.address ||
        draft.pickupLatitude != shipment.pickup?.latitude ||
        draft.pickupLongitude != shipment.pickup?.longitude ||
        draft.pickupNotes != (shipment.pickup?.notes ?? '')) {
      changes['pickup'] = ShipmentLocation(
        address: draft.pickup,
        latitude: draft.pickupLatitude ?? 0,
        longitude: draft.pickupLongitude ?? 0,
        notes: draft.pickupNotes,
      ).toJson();
    }
    if (draft.destination != shipment.dropoff?.address ||
        draft.dropoffLatitude != shipment.dropoff?.latitude ||
        draft.dropoffLongitude != shipment.dropoff?.longitude ||
        draft.dropoffNotes != (shipment.dropoff?.notes ?? '')) {
      changes['dropoff'] = ShipmentLocation(
        address: draft.destination,
        latitude: draft.dropoffLatitude ?? 0,
        longitude: draft.dropoffLongitude ?? 0,
        notes: draft.dropoffNotes,
      ).toJson();
    }
    if (draft.pickupType != shipment.pickupType) {
      changes['pickupType'] = draft.pickupType;
    }
    if (draft.pickupType == 'scheduled' &&
        draft.scheduledAt != shipment.pickupAt) {
      changes['pickupAt'] = draft.scheduledAt?.toUtc().toIso8601String();
    }
    if (draft.paymentMethod != shipment.paymentMethod) {
      changes['paymentMethod'] = draft.paymentMethod;
    }
    if (draft.farePaidBy != shipment.farePaidBy) {
      changes['farePaidBy'] = draft.farePaidBy;
    }
    if (draft.recipientName != (shipment.recipientName ?? '')) {
      changes['recipientName'] = draft.recipientName;
    }
    if (draft.recipientPhone != (shipment.recipientPhone ?? '')) {
      changes['recipientPhone'] = draft.recipientPhone;
    }
    return changes;
  }

  Future<void> _removeUploadedPhoto(ShipmentPhoto photo) async {
    final shipment = widget.draft.shipment;
    if (shipment == null) return;
    setState(() => _isSubmitting = true);
    try {
      widget.draft.shipment = await _service.removePhoto(
        shipment: shipment,
        photoId: photo.id,
      );
    } on ShipmentApiException catch (error) {
      _showError(error.message, field: error.field);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message, {String? field}) {
    if (!mounted) return;
    setState(() {
      _errorMessage = message;
      _errorField = field;
      if (field != null) widget.draft.fieldErrors[field] = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final shipment = widget.draft.shipment;
    final isAiPreflight = _isAiPreflight;
    return CargoPageScaffold(
      title: isAiPreflight ? 'Estimate your cargo' : 'Add cargo photos',
      step: isAiPreflight ? 1 : 5,
      buttonText: isAiPreflight
          ? 'Continue to cargo details'
          : _isSubmitting
          ? 'Saving shipment...'
          : shipment == null
          ? 'Create draft and request prices'
          : 'Upload photos and request prices',
      buttonEnabled: isAiPreflight
          ? !_isAnalyzing && widget.draft.aiProducts.isNotEmpty
          : !_isSubmitting,
      isLoading: !isAiPreflight && _isSubmitting,
      onContinue: isAiPreflight
          ? _continueWithAiEstimate
          : _createAndRequestQuotes,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAiPreflight
                ? 'For the best estimate, include the full item and any readable product or package label in the first photo. Wasla AI analyzes the first photo; you can add more photos for the shipment too.'
                : 'Capture up to 10 JPEG, PNG, or WebP cargo photos. Each photo must be no larger than 5 MB.',
            style: AppTypography.bodySm,
          ),
          const SizedBox(height: 16),
          Text('$_photoCount / 10 photos', style: AppTypography.bodySm),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSubmitting || _photoCount >= 10
                ? null
                : () => _capturePhoto(source: ImageSource.gallery),
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(
              widget.draft.photos.isEmpty
                  ? 'Choose from Gallery'
                  : 'Add another photo',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSubmitting || _photoCount >= 10
                ? null
                : () => _capturePhoto(source: ImageSource.camera),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Take Photo'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed:
                _isSubmitting ||
                    _isAnalyzing ||
                    widget.draft.photos.isEmpty ||
                    widget.draft.aiProducts.isNotEmpty
                ? null
                : _analyzeCargoPhoto,
            icon: _isAnalyzing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(
              _isAnalyzing
                  ? 'Analyzing cargo photo...'
                  : widget.draft.aiProducts.isNotEmpty
                  ? 'Photo analyzed'
                  : 'Analyze cargo photo',
            ),
          ),
          if (widget.draft.aiProducts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _aiEstimateCard(),
            if (!isAiPreflight)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Review the filled cargo details'),
                ),
              ),
          ],
          const SizedBox(height: 12),
          if (widget.draft.photos.isEmpty && (shipment?.photos.isEmpty ?? true))
            _emptyPhotoState()
          else ...[
            for (var index = 0; index < widget.draft.photos.length; index++)
              _pendingPhotoCard(index),
            for (final photo in shipment?.photos ?? const <ShipmentPhoto>[])
              _uploadedPhotoCard(photo),
          ],
          const SizedBox(height: 12),
          Text(
            _photoCount >= 10
                ? 'Photo limit reached (10 / 10 photos)'
                : 'You can upload up to 10 photos.',
            style: TextStyle(color: AppColors.darkGreen, fontSize: 12),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.light,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.accent),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _errorField == null
                        ? 'Unable to continue'
                        : 'Check $_errorField',
                    style: AppTypography.labelSm,
                  ),
                  const SizedBox(height: 6),
                  Text(_errorMessage!, style: AppTypography.bodySm),
                  if (_errorField != null && _errorField != 'photos')
                    TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Edit shipment details'),
                    ),
                ],
              ),
            ),
          ],
          if (shipment != null) ...[
            const SizedBox(height: 16),
            Text(
              'Draft shipment #${shipment.id} · ${shipment.status}',
              style: AppTypography.labelSm,
            ),
            const SizedBox(height: 4),
            Text(
              'The server draft is reused if you retry; a second shipment will not be created.',
              style: AppTypography.bodyXs,
            ),
          ],
          if (!isAiPreflight) ...[
            const SizedBox(height: 20),
            const CargoSectionLabel('Move summary'),
            _SummaryRow(label: 'Cargo', value: widget.draft.category),
            _SummaryRow(label: 'From', value: widget.draft.pickup),
            _SummaryRow(label: 'To', value: widget.draft.destination),
          ],
        ],
      ),
    );
  }

  Widget _emptyPhotoState() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: _isSubmitting
        ? null
        : () => _capturePhoto(source: ImageSource.camera),
    child: Container(
      width: double.infinity,
      height: 150,
      decoration: BoxDecoration(
        color: AppColors.light,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCDD1CE)),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_a_photo_outlined,
            size: 38,
            color: AppColors.darkGreen,
          ),
          SizedBox(height: 8),
          Text('No cargo photos selected or captured'),
        ],
      ),
    ),
  );

  Widget _aiEstimateCard() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('AI visual estimate', style: AppTypography.labelMd),
        const SizedBox(height: 4),
        if (widget.draft.category.isNotEmpty)
          Text(
            'Category: ${widget.draft.category}',
            style: AppTypography.labelSm,
          ),
        for (final product in widget.draft.aiProducts)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${product.name} × ${product.quantity} · '
              'L × W × H: ${product.dimensionsLabel} cm · '
              '${product.weightLabel} kg',
              style: AppTypography.bodySm,
            ),
          ),
        const SizedBox(height: 8),
        Text(
          'Dimensions and weight are visual estimates. Review and edit the filled description and weight before continuing.',
          style: AppTypography.bodyXs,
        ),
      ],
    ),
  );

  Widget _pendingPhotoCard(int index) {
    final photo = widget.draft.photos[index];
    return Card(
      child: Column(
        children: [
          Image.memory(
            photo.bytes,
            width: double.infinity,
            height: 180,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 180,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
          Row(
            children: [
              const Spacer(),
              IconButton(
                tooltip: 'Re-upload photo',
                onPressed: _isSubmitting || _isAnalyzing
                    ? null
                    : () => _capturePhoto(replaceIndex: index),
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Delete photo',
                onPressed: _isSubmitting || _isAnalyzing
                    ? null
                    : () => setState(() {
                        if (index == 0) {
                          widget.draft.clearAiEstimate(
                            clearCategory: _isAiPreflight,
                          );
                        }
                        widget.draft.photos.removeAt(index);
                      }),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _uploadedPhotoCard(ShipmentPhoto photo) => Card(
    child: Column(
      children: [
        Image.network(
          photo.url,
          width: double.infinity,
          height: 180,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(
            height: 180,
            child: Center(child: Icon(Icons.image_outlined)),
          ),
        ),
        Row(
          children: [
            const Expanded(
              child: Text('Uploaded photo (temporary URL, valid for 1 hour)'),
            ),
            IconButton(
              tooltip: 'Remove uploaded photo',
              onPressed: _isSubmitting
                  ? null
                  : () => _removeUploadedPhoto(photo),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.darkGreen, fontSize: 12),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? 'Not provided' : value,
            style: const TextStyle(
              color: AppColors.darkGreen,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
