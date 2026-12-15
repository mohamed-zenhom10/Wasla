import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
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

class StopPhotoPage extends StatefulWidget {
  const StopPhotoPage({
    super.key,
    required this.groupId,
    required this.stop,
    required this.onSave,
  });

  final String groupId;
  final GroupStop stop;
  final ValueChanged<GroupStop> onSave;

  @override
  State<StopPhotoPage> createState() => _StopPhotoPageState();
}

class _StopPhotoPageState extends State<StopPhotoPage> {
  final _picker = ImagePicker();
  final _service = ShipmentGroupService();

  final List<CargoPhotoDraft> _pendingPhotos = [];
  final List<GroupStopPhoto> _existingPhotos = [];
  late GroupStop _currentStop;

  bool _isSubmitting = false;
  bool _isUploadingPhoto = false;
  String? _errorMessage;
  String? _errorField;

  int get _totalPhotoCount => _pendingPhotos.length + _existingPhotoUrls.length;
  List<String> get _existingPhotoUrls =>
      _existingPhotos.map((photo) => photo.url).toList();

  @override
  void initState() {
    super.initState();
    _currentStop = widget.stop;
    _existingPhotos.addAll(widget.stop.photos);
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
    if (widget.stop.id == null) {
      _showError('Stop ID is missing. Please try again.', field: 'stop');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _errorField = null;
    });

    try {
      while (_pendingPhotos.isNotEmpty) {
        final pending = _pendingPhotos.first;
        setState(() => _isUploadingPhoto = true);
        try {
          final uploaded = await _service.uploadStopPhoto(
            groupId: widget.groupId,
            stopId: _currentStop.id!,
            imageBytes: pending.bytes,
            contentType: pending.contentType,
            currentPhotoCount: _existingPhotos.length,
          );
          _existingPhotos.add(uploaded);
          _pendingPhotos.removeAt(0);
          _currentStop = _currentStop.copyWith(photos: _existingPhotos);
          if (mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Photo uploaded successfully')),
            );
          }
        } catch (error) {
          await _reconcileAfterUploadFailure();
          if (!mounted) return;
          _showError('Failed to upload photo: $error', field: 'photos');
          setState(() {
            _isUploadingPhoto = false;
          });
          return;
        }
      }
      setState(() => _isUploadingPhoto = false);

      if (!mounted) return;
      widget.onSave(_currentStop.copyWith(photos: _existingPhotos));
    } on ShipmentGroupException catch (error) {
      _showError(error.message, field: 'photos');
    } on TimeoutException catch (error) {
      final timeoutSeconds = error.duration?.inSeconds ?? 30;
      _showError(
        'Photos could not be saved. The request timed out after $timeoutSeconds seconds. Please retry.',
        field: 'photos',
      );
    } catch (error) {
      _showError('Photos could not be saved. $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _reconcileAfterUploadFailure() async {
    try {
      final group = await _service.getGroup(widget.groupId);
      final stop = group.stops
          .where((item) => item.id == _currentStop.id)
          .firstOrNull;
      if (stop == null) return;
      final knownIds = _existingPhotos.map((photo) => photo.id).toSet();
      final newlyPersisted = stop.photos
          .where((photo) => !knownIds.contains(photo.id))
          .toList();
      _existingPhotos
        ..clear()
        ..addAll(stop.photos);
      for (
        var i = 0;
        i < newlyPersisted.length && _pendingPhotos.isNotEmpty;
        i++
      ) {
        _pendingPhotos.removeAt(0);
      }
      _currentStop = stop;
      if (mounted) setState(() {});
    } on ShipmentGroupException {
      // Keep pending photos so the user can retry if the reconciliation call fails.
    }
  }

  Future<void> _removeUploadedPhoto(GroupStopPhoto photo) async {
    if (_currentStop.id == null) return;
    setState(() => _isSubmitting = true);
    try {
      _currentStop = await _service.deleteStopPhoto(
        groupId: widget.groupId,
        stopId: _currentStop.id!,
        photoId: photo.id,
      );
      if (!mounted) return;
      setState(() {
        _existingPhotos
          ..clear()
          ..addAll(_currentStop.photos);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo deleted successfully')),
      );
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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return CargoPageScaffold(
      title: 'Stop Photos',
      step: 2,
      buttonText: _isSubmitting ? 'Saving...' : 'Save Stop',
      buttonEnabled: !_isSubmitting && !_isUploadingPhoto,
      isLoading: _isSubmitting,
      onContinue: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Capture up to 10 JPEG, PNG, or WebP cargo photos for this stop. Each photo must be no larger than 5 MB.',
            style: AppTypography.bodySm,
          ),
          const SizedBox(height: 16),
          Text('$_totalPhotoCount / 10 photos', style: AppTypography.bodySm),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSubmitting || _totalPhotoCount >= 10
                ? null
                : () => _capturePhoto(source: ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(
              _pendingPhotos.isEmpty
                  ? 'Choose from Gallery'
                  : 'Add another photo',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSubmitting || _totalPhotoCount >= 10
                ? null
                : () => _capturePhoto(source: ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Take Photo'),
          ),
          const SizedBox(height: 12),
          if (_pendingPhotos.isEmpty && _existingPhotoUrls.isEmpty)
            _emptyPhotoState()
          else ...[
            for (var index = 0; index < _pendingPhotos.length; index++)
              _pendingPhotoCard(index),
            for (final photo in _existingPhotos) _uploadedPhotoCard(photo),
          ],
          const SizedBox(height: 12),
          Text(
            _totalPhotoCount >= 10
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
                ],
              ),
            ),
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

  Widget _uploadedPhotoCard(GroupStopPhoto photo) => Card(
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
            const Expanded(child: Text('Uploaded photo')),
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
