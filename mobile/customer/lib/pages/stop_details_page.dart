import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';

const int _maxStopPhotoBytes = 5 * 1024 * 1024;
const int _maxStopPhotoDimension = 1600;
const int _stopPhotoQuality = 85;

Uint8List? _compressStopPhotoBytesSync(List<int> input, String contentType) {
  try {
    final decoded = image.decodeImage(Uint8List.fromList(input));
    if (decoded == null) {
      return null;
    }
    var resized = decoded;
    final longestSide = decoded.width >= decoded.height
        ? decoded.width
        : decoded.height;
    if (longestSide > _maxStopPhotoDimension) {
      final scale = _maxStopPhotoDimension / longestSide;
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
      return image.encodeJpg(resized, quality: _stopPhotoQuality);
    }
    return Uint8List.fromList(input);
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _compressStopPhotoBytesAsync(
  Uint8List bytes,
  String contentType,
) async {
  return _compressStopPhotoBytesSync(bytes, contentType);
}

class StopDetailsPage extends StatefulWidget {
  const StopDetailsPage({
    super.key,
    required this.groupId,
    this.stop,
    this.isEditing = false,
    required this.onSave,
  });

  final String groupId;
  final GroupStop? stop;
  final bool isEditing;
  final ValueChanged<GroupStop> onSave;

  @override
  State<StopDetailsPage> createState() => _StopDetailsPageState();
}

class _StopDetailsPageState extends State<StopDetailsPage> {
  final _formKey = GlobalKey<FormState>();
  final _service = ShipmentGroupService();
  final _picker = ImagePicker();

  // Location fields
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  LatLng? _locationPoint;

  // Cargo fields
  final _cargoDescriptionController = TextEditingController();
  final _itemCountController = TextEditingController();
  final _weightKgController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientPhoneController = TextEditingController();

  String? _cargoCategoryId;
  String? _sizeOptionId;
  String _dropoffAddress = '';
  LatLng? _dropoffPoint;
  bool _isFragile = false;
  String? _paymentMethod;
  String? _farePaidBy;

  // Photos
  final List<CargoPhotoDraft> _pendingPhotos = [];
  final List<String> _existingPhotoUrls = [];

  bool _isSubmitting = false;
  bool _isUploadingPhoto = false;
  String? _errorMessage;
  String? _errorField;

  int get _totalPhotoCount => _pendingPhotos.length + _existingPhotoUrls.length;

  bool get _isEditing => widget.isEditing;

  @override
  void initState() {
    super.initState();
    if (widget.stop != null) {
      _populateFromStop(widget.stop!);
    }
  }

  void _populateFromStop(GroupStop stop) {
    _addressController.text = stop.address;
    _notesController.text = stop.notes ?? '';
    _locationPoint = LatLng(stop.latitude, stop.longitude);

    _cargoCategoryId = stop.cargoCategoryId;
    _sizeOptionId = stop.sizeOptionId;
    _cargoDescriptionController.text = stop.cargoDescription ?? '';
    _itemCountController.text = stop.itemCount?.toString() ?? '';
    _isFragile = stop.isFragile ?? false;
    _weightKgController.text = stop.weightKg?.toString() ?? '';
    _dropoffAddress = stop.dropoffAddress ?? '';
    if (stop.dropoffLatitude != null && stop.dropoffLongitude != null) {
      _dropoffPoint = LatLng(stop.dropoffLatitude!, stop.dropoffLongitude!);
    }
    _paymentMethod = stop.paymentMethod;
    _farePaidBy = stop.farePaidBy;
    _recipientNameController.text = stop.recipientName ?? '';
    _recipientPhoneController.text = stop.recipientPhone ?? '';

    if (stop.photos.isNotEmpty) {
      _existingPhotoUrls.addAll(stop.photos);
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    _cargoDescriptionController.dispose();
    _itemCountController.dispose();
    _weightKgController.dispose();
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Stop Location',
          initialPoint: _locationPoint,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _addressController.text = result.address;
        _locationPoint = result.point;
      });
    }
  }

  Future<void> _pickDropoffLocation() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Drop-off Location',
          initialPoint: _dropoffPoint,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _dropoffAddress = result.address;
        _dropoffPoint = result.point;
      });
    }
  }

  Future<void> _capturePhoto({
    int? replaceIndex,
    ImageSource source = ImageSource.camera,
  }) async {
    if (_totalPhotoCount >= 10 && replaceIndex == null) {
      _showError('A stop can have up to 10 photos.', field: 'photos');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: _stopPhotoQuality,
        maxWidth: _maxStopPhotoDimension.toDouble(),
        maxHeight: _maxStopPhotoDimension.toDouble(),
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
      final compressedBytes = await _compressStopPhotoBytesAsync(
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
          compressedBytes.length > _maxStopPhotoBytes) {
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
          _pendingPhotos.add(photo);
        } else {
          _pendingPhotos[replaceIndex] = photo;
        }
        _errorMessage = null;
        _errorField = null;
      });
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_locationPoint == null) {
      _showError('Please select a stop location', field: 'address');
      return;
    }
    if (_dropoffAddress.isEmpty || _dropoffPoint == null) {
      _showError('Please select a drop-off location', field: 'dropoffAddress');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _errorField = null;
    });

    try {
      List<String> photoUrls = List.from(_existingPhotoUrls);

      // Upload pending photos first
      for (int i = 0; i < _pendingPhotos.length; i++) {
        setState(() => _isUploadingPhoto = true);
        try {
          final stop = widget.stop;
          if (stop != null) {
            final updatedStop = await _service.uploadStopPhoto(
              widget.groupId,
              stop.id,
              '', // photoUrl will be returned from the server
            );
            // The server should return the updated stop with new photo URL
            // For now, we'll rely on the returned stop
            photoUrls = updatedStop.photos;
          }
        } catch (e) {
          if (!mounted) return;
          _showError('Failed to upload photo: $e', field: 'photos');
          setState(() => _isUploadingPhoto = false);
          return;
        }
      }

      // Prepare cargo fields for API
      final cargoCategoryId = _cargoCategoryId?.trim();
      final sizeOptionId = _sizeOptionId?.trim();
      final cargoDescription = _cargoDescriptionController.text.trim();
      final itemCount = int.tryParse(_itemCountController.text.trim());
      final weightKg = double.tryParse(_weightKgController.text.trim());
      final paymentMethod = _paymentMethod?.trim();
      final farePaidBy = _farePaidBy?.trim();
      final recipientName = _recipientNameController.text.trim();
      final recipientPhone = _recipientPhoneController.text.trim();
      final notes = _notesController.text.trim();

      GroupStop savedStop;
      final cargoCategoryIdValue = cargoCategoryId ?? '';
      final sizeOptionIdValue = sizeOptionId ?? '';
      final paymentMethodValue = paymentMethod ?? '';
      final farePaidByValue = farePaidBy ?? '';
      final recipientNameValue = recipientName;
      final recipientPhoneValue = recipientPhone;

      if (_isEditing && widget.stop != null) {
        savedStop = await _service.updateStop(
          widget.groupId,
          widget.stop!.id,
          address: _addressController.text.trim(),
          latitude: _locationPoint!.latitude,
          longitude: _locationPoint!.longitude,
          notes: notes.isEmpty ? null : notes,
          cargoCategoryId: cargoCategoryIdValue.isEmpty ? null : cargoCategoryIdValue,
          sizeOptionId: sizeOptionIdValue.isEmpty ? null : sizeOptionIdValue,
          cargoDescription: cargoDescription.isEmpty ? null : cargoDescription,
          itemCount: itemCount ?? 0,
          isFragile: _isFragile,
          weightKg: weightKg,
          dropoffAddress: _dropoffAddress.isEmpty ? null : _dropoffAddress,
          dropoffLatitude: _dropoffPoint!.latitude,
          dropoffLongitude: _dropoffPoint!.longitude,
          paymentMethod: paymentMethodValue.isEmpty ? null : paymentMethodValue,
          farePaidBy: farePaidByValue.isEmpty ? null : farePaidByValue,
          recipientName: recipientNameValue.isEmpty ? null : recipientNameValue,
          recipientPhone: recipientPhoneValue.isEmpty ? null : recipientPhoneValue,
          photos: photoUrls.isEmpty ? null : photoUrls,
        );
      } else {
        savedStop = await _service.addStop(
          widget.groupId,
          address: _addressController.text.trim(),
          latitude: _locationPoint!.latitude,
          longitude: _locationPoint!.longitude,
          notes: notes.isEmpty ? null : notes,
          sequence: _isEditing && widget.stop != null
              ? widget.stop!.sequence ?? 0
              : 0, // Will be set by server
          cargoCategoryId: cargoCategoryIdValue.isEmpty ? null : cargoCategoryIdValue,
          sizeOptionId: sizeOptionIdValue.isEmpty ? null : sizeOptionIdValue,
          cargoDescription: cargoDescription.isEmpty ? null : cargoDescription,
          itemCount: itemCount ?? 0,
          isFragile: _isFragile,
          weightKg: weightKg,
          dropoffAddress: _dropoffAddress.isEmpty ? null : _dropoffAddress,
          dropoffLatitude: _dropoffPoint!.latitude,
          dropoffLongitude: _dropoffPoint!.longitude,
          paymentMethod: paymentMethodValue.isEmpty ? null : paymentMethodValue,
          farePaidBy: farePaidByValue.isEmpty ? null : farePaidByValue,
          recipientName: recipientNameValue.isEmpty ? null : recipientNameValue,
          recipientPhone: recipientPhoneValue.isEmpty ? null : recipientPhoneValue,
          photos: photoUrls.isEmpty ? null : photoUrls,
        );
      }

      if (!mounted) return;
      widget.onSave(savedStop);
    } on ShipmentGroupException catch (error) {
      _showError(error.message, field: 'shipment');
    } on TimeoutException catch (error) {
      final timeoutSeconds = error.duration?.inSeconds ?? 30;
      _showError(
        'The stop could not be saved. The request timed out after $timeoutSeconds seconds. Please retry.',
        field: 'shipment',
      );
    } catch (error) {
      _showError('The stop could not be saved. $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _removeUploadedPhoto(String photoUrl) async {
    final stop = widget.stop;
    if (stop == null) return;
    setState(() => _isSubmitting = true);
    try {
      final updatedStop = await _service.deleteStopPhoto(
        widget.groupId,
        stop.id,
        photoUrl,
      );
      if (!mounted) return;
      setState(() {
        _existingPhotoUrls.clear();
        _existingPhotoUrls.addAll(updatedStop.photos);
      });
    } on ShipmentGroupException catch (error) {
      _showError(error.message, field: 'photos');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message, {String? field}) {
    if (!mounted) return;
    setState(() {
      _errorMessage = message;
      _errorField = field;
    });
  }

  @override
  Widget build(BuildContext context) {
    final step = _isEditing ? 2 : 1;

    return CargoPageScaffold(
      title: _isEditing ? 'Edit Stop Details' : 'Add Stop Details',
      step: step,
      buttonText: _isSubmitting ? 'Saving...' : 'Save Stop',
      buttonEnabled: !_isSubmitting && !_isUploadingPhoto,
      isLoading: _isSubmitting,
      onContinue: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stop Location Section
            CargoSectionLabel('Stop Location'),
            _LocationInput(
              controller: _addressController,
              label: 'Stop Address',
              hint: 'Enter stop address',
              onTap: _pickLocation,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter stop address';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            _LabeledInput(
              label: 'Notes (Optional)',
              controller: _notesController,
              icon: Icons.note_outlined,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              maxLines: 2,
            ),

            const SizedBox(height: 24),
            CargoSectionLabel('Drop-off Location'),
            _LocationInput(
              controller: TextEditingController(text: _dropoffAddress),
              label: 'Drop-off Address',
              hint: 'Enter drop-off address',
              onTap: _pickDropoffLocation,
              readOnly: true,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter drop-off address';
                }
                return null;
              },
            ),

            const SizedBox(height: 24),
            CargoSectionLabel('Cargo Details'),

            // Cargo Category
            DropdownButtonFormField<String>(
              initialValue: _cargoCategoryId?.isNotEmpty == true ? _cargoCategoryId : null,
              decoration: InputDecoration(
                labelText: 'Cargo Category',
                prefixIcon: const Icon(Icons.category_outlined, color: AppColors.darkGreen),
                filled: true,
                fillColor: AppColors.light,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide(color: AppColors.borderLight),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              style: AppTypography.bodyMd,
              hint: const Text('Select category'),
              items: const [
                DropdownMenuItem(value: 'furniture', child: Text('Furniture')),
                DropdownMenuItem(value: 'electronics', child: Text('Electronics')),
                DropdownMenuItem(value: 'appliances', child: Text('Appliances')),
                DropdownMenuItem(value: 'boxes', child: Text('Boxes & Packages')),
                DropdownMenuItem(value: 'other', child: Text('Other')),
              ],
              onChanged: (value) => setState(() => _cargoCategoryId = value),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Select cargo category';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Size Option
            DropdownButtonFormField<String>(
              initialValue: _sizeOptionId?.isNotEmpty == true ? _sizeOptionId : null,
              decoration: InputDecoration(
                labelText: 'Size Option',
                prefixIcon: const Icon(Icons.straighten_outlined, color: AppColors.darkGreen),
                filled: true,
                fillColor: AppColors.light,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide(color: AppColors.borderLight),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              style: AppTypography.bodyMd,
              hint: const Text('Select size'),
              items: const [
                DropdownMenuItem(value: 'small', child: Text('Small')),
                DropdownMenuItem(value: 'medium', child: Text('Medium')),
                DropdownMenuItem(value: 'large', child: Text('Large')),
                DropdownMenuItem(value: 'extra_large', child: Text('Extra Large')),
              ],
              onChanged: (value) => setState(() => _sizeOptionId = value),
            ),
            const SizedBox(height: 12),

            // Cargo Description
            CargoTextField(
              controller: _cargoDescriptionController,
              label: 'Cargo Description',
              hint: 'Describe the cargo',
              maxLines: 3,
            ),
            const SizedBox(height: 12),

            // Item Count & Weight Row
            Row(
              children: [
                Expanded(
                  child: CargoTextField(
                    controller: _itemCountController,
                    label: 'Item Count',
                    hint: 'e.g., 5',
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      if (value != null && value.isNotEmpty) {
                        final count = int.tryParse(value);
                        if (count == null || count < 1) {
                          return 'Enter valid count';
                        }
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CargoTextField(
                    controller: _weightKgController,
                    label: 'Weight (kg)',
                    hint: 'e.g., 10.5',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (value) {
                      if (value != null && value.isNotEmpty) {
                        final weight = double.tryParse(value);
                        if (weight == null || weight <= 0) {
                          return 'Enter valid weight';
                        }
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Fragile checkbox
            CheckboxListTile(
              title: Text('Fragile', style: AppTypography.bodyMd),
              value: _isFragile,
              onChanged: (value) =>
                  setState(() => _isFragile = value ?? false),
              activeColor: AppColors.accent,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),

            const SizedBox(height: 24),
            CargoSectionLabel('Payment & Recipient'),

            // Payment Method
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod?.isNotEmpty == true ? _paymentMethod : null,
              decoration: InputDecoration(
                labelText: 'Payment Method',
                prefixIcon: const Icon(Icons.payment_outlined, color: AppColors.darkGreen),
                filled: true,
                fillColor: AppColors.light,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide(color: AppColors.borderLight),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              style: AppTypography.bodyMd,
              hint: const Text('Select payment method'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Cash')),
                DropdownMenuItem(value: 'wallet', child: Text('Wallet')),
                DropdownMenuItem(value: 'card', child: Text('Card')),
              ],
              onChanged: (value) => setState(() => _paymentMethod = value),
            ),
            const SizedBox(height: 12),

            // Fare Paid By
            DropdownButtonFormField<String>(
              initialValue: _farePaidBy?.isNotEmpty == true ? _farePaidBy : null,
              decoration: InputDecoration(
                labelText: 'Fare Paid By',
                prefixIcon: const Icon(Icons.person_outline, color: AppColors.darkGreen),
                filled: true,
                fillColor: AppColors.light,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide(color: AppColors.borderLight),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              style: AppTypography.bodyMd,
              hint: const Text('Select who pays'),
              items: const [
                DropdownMenuItem(value: 'sender', child: Text('Sender')),
                DropdownMenuItem(value: 'recipient', child: Text('Recipient')),
              ],
              onChanged: (value) => setState(() => _farePaidBy = value),
            ),
            const SizedBox(height: 12),

            // Recipient Name
            CargoTextField(
              controller: _recipientNameController,
              label: 'Recipient Name',
              hint: 'Enter recipient name',
              keyboardType: TextInputType.name,
            ),
            const SizedBox(height: 12),

            // Recipient Phone
            CargoTextField(
              controller: _recipientPhoneController,
              label: 'Recipient Phone',
              hint: 'Enter recipient phone',
              keyboardType: TextInputType.phone,
            ),

            const SizedBox(height: 24),
            CargoSectionLabel('Photos'),
            Text(
              'Add up to 10 photos of the cargo at this stop. Each photo must be no larger than 5 MB.',
              style: AppTypography.bodySm,
            ),
            const SizedBox(height: 12),

            // Photo upload buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSubmitting || _totalPhotoCount >= 10
                        ? null
                        : () => _capturePhoto(source: ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_pendingPhotos.isEmpty
                        ? 'Choose from Gallery'
                        : 'Add another photo'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSubmitting || _totalPhotoCount >= 10
                        ? null
                        : () => _capturePhoto(source: ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Take Photo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Pending photos
            for (var index = 0; index < _pendingPhotos.length; index++)
              _pendingPhotoCard(index),

            // Existing uploaded photos
            for (final photoUrl in _existingPhotoUrls)
              _uploadedPhotoCard(photoUrl),

            if (_totalPhotoCount == 0) _emptyPhotoState(),

            const SizedBox(height: 12),
            Text(
              _totalPhotoCount >= 10
                  ? 'Photo limit reached (10 / 10 photos)'
                  : '$_totalPhotoCount / 10 photos',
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
                  ],
                ),
              ),
            ],
          ],
        ),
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

  Widget _pendingPhotoCard(int index) {
    final photo = _pendingPhotos[index];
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
                tooltip: 'Replace photo',
                onPressed: _isSubmitting
                    ? null
                    : () => _capturePhoto(replaceIndex: index),
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Delete photo',
                onPressed: _isSubmitting
                    ? null
                    : () => setState(() {
                          _pendingPhotos.removeAt(index);
                        }),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _uploadedPhotoCard(String photoUrl) => Card(
        child: Column(
          children: [
            Image.network(
              photoUrl,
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
                  child: Text('Uploaded photo'),
                ),
                IconButton(
                  tooltip: 'Remove uploaded photo',
                  onPressed: _isSubmitting
                      ? null
                      : () => _removeUploadedPhoto(photoUrl),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      );
}

class _LocationInput extends StatelessWidget {
  const _LocationInput({
    required this.controller,
    required this.label,
    required this.hint,
    required this.onTap,
    this.validator,
    this.readOnly = true,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final VoidCallback onTap;
  final String? Function(String?)? validator;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.labelMd),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          readOnly: readOnly,
          onTap: onTap,
          style: AppTypography.bodyMd,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTypography.bodySm.copyWith(color: AppColors.gray),
            prefixIcon: const Icon(Icons.location_on_outlined, color: AppColors.darkGreen),
            suffixIcon: const Icon(Icons.chevron_right, color: AppColors.darkGreen),
            filled: true,
            fillColor: AppColors.light,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: AppColors.borderLight),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(color: AppColors.accent, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(color: AppColors.accent),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
          validator: validator,
        ),
      ],
    );
  }
}

class _LabeledInput extends StatelessWidget {
  const _LabeledInput({
    required this.label,
    required this.controller,
    required this.icon,
    required this.keyboardType,
    required this.textInputAction,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.labelMd),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          maxLines: maxLines,
          style: AppTypography.bodyMd,
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: AppColors.darkGreen),
            filled: true,
            fillColor: AppColors.light,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: AppColors.borderLight),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(color: AppColors.accent, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
      ],
    );
  }
}