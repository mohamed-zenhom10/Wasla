import 'dart:async';

import 'package:country_code_picker/country_code_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/pages/stop_photo_page.dart';
import 'package:main/services/international_phone_number.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

class StopDetailsPage extends StatefulWidget {
  const StopDetailsPage({
    super.key,
    required this.groupId,
    this.stop,
    this.isEditing = false,
    required this.onSave,
    required this.paymentMethod,
    required this.farePaidBy,
  });

  final String groupId;
  final GroupStop? stop;
  final bool isEditing;
  final ValueChanged<GroupStop> onSave;
  final String? paymentMethod;
  final String? farePaidBy;

  @override
  State<StopDetailsPage> createState() => _StopDetailsPageState();
}

class _StopDetailsPageState extends State<StopDetailsPage> {
  final _formKey = GlobalKey<FormState>();
  final _service = ShipmentGroupService();

  // Location fields (for the stop/dropoff location)
  final _addressController = TextEditingController();
  final _cargoDescriptionController = TextEditingController();
  final _recipientNameController = TextEditingController();
  late final TextEditingController _recipientPhoneController;
  IsoCode _recipientPhoneCountry = IsoCode.EG;
  LatLng? _locationPoint;

  // Cargo category
  List<ShipmentCargoCategory> _cargoCategories = [];
  String? _selectedCargoCategoryId;
  bool _isLoadingCategories = true;
  String? _categoriesError;

  // Cargo details (matching Single Shipment flow)
  final _itemCountController = TextEditingController();
  final _weightController = TextEditingController();
  String? _selectedSizeOptionId;
  bool _isFragile = false;

  bool _isSubmitting = false;
  String? _errorMessage;
  String? _errorField;

  bool get _isEditing => widget.isEditing;

  List<ShipmentSizeOption> get _sizeOptions {
    if (_selectedCargoCategoryId == null) return [];
    final category = _cargoCategories.firstWhere(
      (c) => c.id == _selectedCargoCategoryId,
      orElse: () => ShipmentCargoCategory(id: '', nameEn: '', sizes: []),
    );
    return category.activeSizes;
  }

  @override
  void initState() {
    super.initState();
    _recipientPhoneController = TextEditingController();
    _loadCargoCategories();
    if (widget.stop != null) {
      _populateFromStop(widget.stop!);
    }
  }

  Future<void> _loadCargoCategories() async {
    setState(() {
      _isLoadingCategories = true;
      _categoriesError = null;
    });
    try {
      final categories = await _service.getCargoCategories();
      if (!mounted) return;
      setState(() {
        _cargoCategories = categories;
        _isLoadingCategories = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _categoriesError = e.toString();
        _isLoadingCategories = false;
      });
    }
  }

  void _populateFromStop(GroupStop stop) {
    _addressController.text = stop.address;
    _cargoDescriptionController.text = stop.cargoDescription ?? '';
    _recipientNameController.text =
        stop.recipientName ?? stop.recipient?.name ?? '';
    final phone = InternationalPhoneNumber.split(
      stop.recipientPhone ?? stop.recipient?.phone ?? '',
    );
    if (phone != null) {
      _recipientPhoneCountry = phone.country;
      _recipientPhoneController.text = phone.nationalNumber;
    } else {
      _recipientPhoneController.text =
          stop.recipientPhone ?? stop.recipient?.phone ?? '';
    }
    _selectedCargoCategoryId = stop.cargoCategoryId;
    _itemCountController.text = stop.itemCount?.toString() ?? '';
    _weightController.text = stop.weightKg?.toString() ?? '';
    _selectedSizeOptionId = stop.sizeOptionId;
    _isFragile = stop.isFragile ?? false;

    _locationPoint = LatLng(stop.latitude, stop.longitude);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _cargoDescriptionController.dispose();
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    _itemCountController.dispose();
    _weightController.dispose();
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

  Future<void> _saveAndNavigateToPhotos() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCargoCategoryId == null ||
        !_cargoCategories.any(
          (category) => category.id == _selectedCargoCategoryId,
        )) {
      _showError('Choose a cargo category.', field: 'cargoCategoryId');
      return;
    }
    if (_locationPoint == null) {
      _showError('Please select a stop location', field: 'address');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _errorField = null;
    });

    try {
      // Prepare cargo description for API
      final cargoDescription = _cargoDescriptionController.text.trim();
      final itemCount = int.tryParse(_itemCountController.text.trim());
      final weightKg = double.tryParse(_weightController.text.trim());

      final stopToSave = GroupStop(
        id: widget.stop?.id,
        address: _addressController.text.trim(),
        latitude: _locationPoint!.latitude,
        longitude: _locationPoint!.longitude,
        cargoDescription: cargoDescription.isEmpty ? null : cargoDescription,
        itemCount: itemCount,
        sizeOptionId: _selectedSizeOptionId,
        isFragile: _isFragile,
        weightKg: weightKg,
        order: widget.stop?.order ?? 1,
        photos: widget.stop?.photos ?? const [],
        cargoCategoryId: _selectedCargoCategoryId,
        paymentMethod: widget.paymentMethod,
        farePaidBy: widget.farePaidBy,
        recipientName: _recipientNameController.text.trim(),
        recipientPhone:
            InternationalPhoneNumber.toE164(
              _recipientPhoneController.text,
              _recipientPhoneCountry,
            ) ??
            '',
      );

      GroupStop savedStop;

      if (_isEditing && widget.stop != null && widget.stop!.id != null) {
        savedStop = await _service.updateStop(
          groupId: widget.groupId,
          stopId: widget.stop!.id!,
          stop: stopToSave,
        );
      } else {
        savedStop = await _service.addStop(
          groupId: widget.groupId,
          stop: stopToSave,
        );
      }

      if (!mounted) return;

      // Navigate to the dedicated photo page
      final photoResult = await Navigator.of(context).push<GroupStop>(
        MaterialPageRoute(
          builder: (_) => StopPhotoPage(
            groupId: widget.groupId,
            stop: savedStop,
            onSave: (updatedStop) {
              Navigator.of(context).pop(updatedStop);
            },
          ),
        ),
      );

      if (!mounted) return;

      // Return the result (with photos) to the caller
      widget.onSave(photoResult ?? savedStop);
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
      buttonText: _isSubmitting ? 'Saving...' : 'Capture Images',
      buttonEnabled: !_isSubmitting,
      isLoading: _isSubmitting,
      onContinue: _saveAndNavigateToPhotos,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stop Location Section (this is the dropoff location)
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
              label: 'Cargo Description',
              controller: _cargoDescriptionController,
              icon: Icons.description_outlined,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              maxLines: 2,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Describe the cargo' : null,
            ),

            const SizedBox(height: 24),
            CargoSectionLabel('Cargo Details'),

            const SizedBox(height: 12),

            // Cargo Category Selector
            _CargoCategorySelector(
              categories: _cargoCategories,
              selectedCategoryId: _selectedCargoCategoryId,
              isLoading: _isLoadingCategories,
              error: _categoriesError,
              onChanged: (value) {
                setState(() {
                  _selectedCargoCategoryId = value;
                  // Reset size option when category changes
                  _selectedSizeOptionId = null;
                });
              },
              onRetry: _loadCargoCategories,
            ),

            const SizedBox(height: 12),

            _LabeledInput(
              label: 'Recipient Name',
              controller: _recipientNameController,
              icon: Icons.person_outline,
              keyboardType: TextInputType.name,
              textInputAction: TextInputAction.next,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter the recipient name'
                  : null,
            ),
            const SizedBox(height: 12),
            _recipientPhoneField(),
            const SizedBox(height: 24),

            // Number of items
            _LabeledInput(
              label: 'Number of Items',
              controller: _itemCountController,
              icon: Icons.format_list_numbered,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final count = int.tryParse((value ?? '').trim());
                return count == null || count < 1
                    ? 'Enter a number greater than zero'
                    : null;
              },
            ),

            const SizedBox(height: 12),

            // Size Option Selector
            if (_sizeOptions.isNotEmpty) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Approximate Cargo Size', style: AppTypography.labelMd),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue:
                        _sizeOptions.any(
                          (size) => size.id == _selectedSizeOptionId,
                        )
                        ? _selectedSizeOptionId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      hintText: 'Choose a size',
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
                        borderSide: const BorderSide(
                          color: AppColors.accent,
                          width: 2,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    style: AppTypography.bodyMd,
                    items: [
                      for (final size in _sizeOptions)
                        DropdownMenuItem(
                          value: size.id,
                          child: Text(size.displayName('en')),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedSizeOptionId = value;
                      });
                    },
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please select a cargo size';
                      }
                      return null;
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Weight in kg
            _LabeledInput(
              label: 'Weight in kg (optional)',
              controller: _weightController,
              icon: Icons.monitor_weight_outlined,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return null;
                final weight = double.tryParse(text);
                return weight == null || weight <= 0
                    ? 'Enter a valid weight'
                    : null;
              },
            ),

            const SizedBox(height: 12),

            // Fragile toggle
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Fragile Cargo', style: AppTypography.bodyMd),
              subtitle: Text(
                'Requires careful handling',
                style: AppTypography.bodySm,
              ),
              value: _isFragile,
              onChanged: (value) => setState(() => _isFragile = value),
              activeThumbColor: AppColors.accent,
            ),

            const SizedBox(height: 12),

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

  Widget _recipientPhoneField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Recipient Phone', style: AppTypography.labelMd),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
          color: AppColors.light,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          children: [
            CountryCodePicker(
              initialSelection: _recipientPhoneCountry.name,
              favorite: const ['+20', 'US'],
              countryFilter: IsoCode.values
                  .map((country) => country.name)
                  .toList(growable: false),
              showCountryOnly: false,
              showOnlyCountryWhenClosed: false,
              showDropDownButton: true,
              showFlag: true,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: AppTypography.bodySm,
              dialogTextStyle: AppTypography.bodySm,
              searchStyle: AppTypography.bodySm,
              dialogBackgroundColor: AppColors.white,
              onChanged: (country) {
                final code = country.code;
                if (code == null) return;
                final matches = IsoCode.values.where(
                  (item) => item.name == code,
                );
                if (matches.isEmpty) return;
                setState(() => _recipientPhoneCountry = matches.first);
                _formKey.currentState?.validate();
              },
            ),
            Container(width: 1, height: 28, color: AppColors.borderLight),
            Expanded(
              child: TextFormField(
                controller: _recipientPhoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                style: AppTypography.bodyMd,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9\s()-]')),
                ],
                validator: (value) =>
                    InternationalPhoneNumber.parse(
                          value ?? '',
                          _recipientPhoneCountry,
                        ) ==
                        null
                    ? 'Enter a valid phone number for the selected country'
                    : null,
                decoration: InputDecoration(
                  hintText: 'Phone number',
                  hintStyle: AppTypography.bodySm.copyWith(
                    color: AppColors.gray,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _LocationInput extends StatelessWidget {
  const _LocationInput({
    required this.controller,
    required this.label,
    required this.hint,
    required this.onTap,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final VoidCallback onTap;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.labelMd),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          onTap: onTap,
          style: AppTypography.bodyMd,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTypography.bodySm.copyWith(color: AppColors.gray),
            prefixIcon: const Icon(
              Icons.location_on_outlined,
              color: AppColors.darkGreen,
            ),
            suffixIcon: const Icon(
              Icons.chevron_right,
              color: AppColors.darkGreen,
            ),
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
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
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final int maxLines;
  final String? Function(String?)? validator;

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
          validator: validator,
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
      ],
    );
  }
}

/// Cargo category selector widget for stop details page
class _CargoCategorySelector extends StatelessWidget {
  const _CargoCategorySelector({
    required this.categories,
    required this.selectedCategoryId,
    required this.isLoading,
    required this.error,
    required this.onChanged,
    required this.onRetry,
  });

  final List<ShipmentCargoCategory> categories;
  final String? selectedCategoryId;
  final bool isLoading;
  final String? error;
  final ValueChanged<String?> onChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cargo Category', style: AppTypography.labelMd),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.light,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.accent),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Failed to load cargo categories',
                  style: AppTypography.bodySm.copyWith(color: AppColors.accent),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cargo Category', style: AppTypography.labelMd),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: selectedCategoryId,
          isExpanded: true,
          style: AppTypography.bodyMd,
          decoration: InputDecoration(
            hintText: 'Select cargo category',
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
          items: categories.map((category) {
            return DropdownMenuItem<String>(
              value: category.id,
              child: Text(category.displayName('en')),
            );
          }).toList(),
          onChanged: onChanged,
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please select a cargo category';
            }
            return null;
          },
        ),
      ],
    );
  }
}
