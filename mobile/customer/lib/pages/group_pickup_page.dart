import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/theme/app_theme.dart';

class GroupPickupPage extends StatefulWidget {
  const GroupPickupPage({
    super.key,
    required this.onComplete,
    this.initialPickup,
    this.initialHelpersCount = 0,
    this.initialPaymentMethod,
    this.initialFarePaidBy,
  });

  final ValueChanged<(GroupPickup, int, String?, String?)> onComplete;
  final GroupPickup? initialPickup;
  final int initialHelpersCount;
  final String? initialPaymentMethod;
  final String? initialFarePaidBy;

  @override
  State<GroupPickupPage> createState() => _GroupPickupPageState();
}

class _GroupPickupPageState extends State<GroupPickupPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  final _helpersCountController = TextEditingController();

  LatLng? _pickupPoint;
  String? _zoneId;
  int _helpersCount = 0;
  String? _selectedPaymentMethod;
  String? _selectedFarePaidBy;

  @override
  void initState() {
    super.initState();
    _selectedPaymentMethod = widget.initialPaymentMethod;
    _selectedFarePaidBy = widget.initialFarePaidBy;
    if (widget.initialPickup != null) {
      _addressController.text = widget.initialPickup!.address;
      _notesController.text = widget.initialPickup!.notes ?? '';
      _pickupPoint = LatLng(
        widget.initialPickup!.latitude,
        widget.initialPickup!.longitude,
      );
      _zoneId = widget.initialPickup!.zoneId;
    }
    _helpersCount = widget.initialHelpersCount;
    _helpersCountController.text = _helpersCount.toString();
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    _helpersCountController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Pickup Location',
          initialPoint: _pickupPoint,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _addressController.text = result.address;
        _pickupPoint = result.point;
        _zoneId = null;
      });
    }
  }

  void _incrementHelpers() {
    setState(() {
      if (_helpersCount < 20) {
        _helpersCount++;
        _helpersCountController.text = _helpersCount.toString();
      }
    });
  }

  void _decrementHelpers() {
    setState(() {
      if (_helpersCount > 0) {
        _helpersCount--;
        _helpersCountController.text = _helpersCount.toString();
      }
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_pickupPoint == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a pickup location')),
      );
      return;
    }

    final pickup = GroupPickup(
      address: _addressController.text.trim(),
      latitude: _pickupPoint!.latitude,
      longitude: _pickupPoint!.longitude,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      zoneId: _zoneId,
    );

    widget.onComplete((pickup, _helpersCount, _selectedPaymentMethod, _selectedFarePaidBy));
  }

  @override
  Widget build(BuildContext context) {
    return CargoPageScaffold(
      title: 'Group Pickup',
      step: 0,
      buttonText: 'Continue',
      onContinue: _submit,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Where should we pick up?',
              style: AppTypography.headingSm,
            ),
            const SizedBox(height: 16),
            CargoTextField(
              controller: _addressController,
              label: 'Pickup Location',
              hint: 'Enter pickup address',
              icon: Icons.location_on_outlined,
              readOnly: true,
              onTap: _pickLocation,
              suffixIcon: const Icon(Icons.chevron_right, color: AppColors.darkGreen),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter pickup address';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text(
              'Helpers Count',
              style: AppTypography.labelMd,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                InkWell(
                  onTap: _decrementHelpers,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.light,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: const Icon(Icons.remove, color: AppColors.darkGreen, size: 24),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: CargoTextField(
                    controller: _helpersCountController,
                    label: 'Number of Helpers',
                    hint: '0',
                    icon: Icons.people_outline,
                    keyboardType: TextInputType.number,
                    readOnly: true,
                    onTap: () {},
                  ),
                ),
                const SizedBox(width: 16),
                InkWell(
                  onTap: _incrementHelpers,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.light,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: const Icon(Icons.add, color: AppColors.darkGreen, size: 24),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Helpers assist with loading/unloading at pickup and all stops.',
              style: AppTypography.bodySm.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: 24),
            CargoTextField(
              controller: _notesController,
              label: 'Notes (Optional)',
              hint: 'Enter notes for the driver',
              icon: Icons.note_outlined,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              maxLines: 3,
            ),
            const SizedBox(height: 24),
            Text(
              'Payment Method',
              style: AppTypography.labelMd,
            ),
            const SizedBox(height: 8),
            _PaymentMethodCard(
              title: 'Cash',
              subtitle: 'Pay the driver directly',
              selected: _selectedPaymentMethod == 'cash' || _selectedPaymentMethod == null,
              enabled: true,
              onTap: () => setState(() => _selectedPaymentMethod = 'cash'),
            ),
            const SizedBox(height: 10),
            _PaymentMethodCard(
              title: 'Wallet',
              subtitle: 'Pay from your wallet balance',
              selected: _selectedPaymentMethod == 'wallet',
              enabled: true,
              onTap: () => setState(() => _selectedPaymentMethod = 'wallet'),
            ),
            const SizedBox(height: 10),
            _PaymentMethodCard(
              title: 'No default',
              subtitle: 'Choose a method for each shipment',
              selected: _selectedPaymentMethod == null,
              enabled: true,
              onTap: () => setState(() => _selectedPaymentMethod = null),
            ),
            const SizedBox(height: 24),
            Text(
              'Fare Paid By',
              style: AppTypography.labelMd,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedFarePaidBy,
              decoration: InputDecoration(
                hintText: 'Who pays the fare?',
                filled: true,
                fillColor: AppColors.light,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
                ),
              ),
              items: const [
                DropdownMenuItem(value: 'sender', child: Text('Sender')),
                DropdownMenuItem(value: 'recipient', child: Text('Recipient')),
              ],
              onChanged: (value) => setState(() => _selectedFarePaidBy = value),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please select who pays the fare';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            NoticePanel(
              icon: Icons.info_outline,
              text: 'The driver will call you when arriving at the pickup location.',
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentMethodCard extends StatelessWidget {
  const _PaymentMethodCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF2EF) : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.borderLight,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600)),
                  Text(subtitle, style: AppTypography.bodyXs),
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: selected ? AppColors.accent : AppColors.gray,
            ),
          ],
        ),
      ),
    );
  }
}