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
    this.initialPaymentMethod = 'cash',
    this.initialFarePaidBy = 'sender',
    this.initialPickupType = 'now',
    this.initialPickupAt,
  });

  final ValueChanged<(GroupPickup, int, String, String, String, DateTime?)>
  onComplete;
  final GroupPickup? initialPickup;
  final int initialHelpersCount;
  final String initialPaymentMethod;
  final String initialFarePaidBy;
  final String initialPickupType;
  final DateTime? initialPickupAt;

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
  late String _selectedPaymentMethod;
  late String _selectedFarePaidBy;
  late String _pickupType;
  DateTime? _scheduledAt;

  @override
  void initState() {
    super.initState();
    _selectedPaymentMethod = widget.initialPaymentMethod;
    _selectedFarePaidBy = widget.initialFarePaidBy;
    _pickupType = widget.initialPickupType;
    _scheduledAt = widget.initialPickupAt;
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

    if (_pickupType == 'scheduled' && _scheduledAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a pickup date and time')),
      );
      return;
    }

    widget.onComplete((
      pickup,
      _helpersCount,
      _selectedPaymentMethod,
      _selectedFarePaidBy,
      _pickupType,
      _pickupType == 'scheduled' ? _scheduledAt : null,
    ));
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt?.isBefore(now) == true
        ? now.add(const Duration(hours: 1))
        : _scheduledAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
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
            Text('Where should we pick up?', style: AppTypography.headingSm),
            const SizedBox(height: 16),
            CargoTextField(
              controller: _addressController,
              label: 'Pickup Location',
              hint: 'Enter pickup address',
              icon: Icons.location_on_outlined,
              readOnly: true,
              onTap: _pickLocation,
              suffixIcon: const Icon(
                Icons.chevron_right,
                color: AppColors.darkGreen,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter pickup address';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text('Helpers Count', style: AppTypography.labelMd),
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
                    child: const Icon(
                      Icons.remove,
                      color: AppColors.darkGreen,
                      size: 24,
                    ),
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
                    child: const Icon(
                      Icons.add,
                      color: AppColors.darkGreen,
                      size: 24,
                    ),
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
            const CargoSectionLabel('Pickup schedule'),
            DropdownButtonFormField<String>(
              initialValue: _pickupType,
              decoration: const InputDecoration(labelText: 'Pickup time'),
              style: AppTypography.bodyMd,
              items: const [
                DropdownMenuItem(
                  value: 'now',
                  child: Text('As soon as possible'),
                ),
                DropdownMenuItem(value: 'scheduled', child: Text('Schedule')),
              ],
              onChanged: (value) => setState(() {
                if (value != null) _pickupType = value;
              }),
            ),
            if (_pickupType == 'scheduled') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickSchedule,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _scheduledAt == null
                      ? 'Choose pickup date and time'
                      : '${_scheduledAt!.day}/${_scheduledAt!.month}/${_scheduledAt!.year} '
                            '${TimeOfDay.fromDateTime(_scheduledAt!).format(context)}',
                ),
              ),
            ],
            const SizedBox(height: 24),
            DropdownButtonFormField<String>(
              initialValue: _selectedPaymentMethod,
              decoration: const InputDecoration(labelText: 'Payment method'),
              style: AppTypography.bodyMd,
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Cash')),
                DropdownMenuItem(value: 'wallet', child: Text('Wallet')),
              ],
              onChanged: (value) => setState(() {
                if (value == null) return;
                _selectedPaymentMethod = value;
                if (value == 'wallet') _selectedFarePaidBy = 'sender';
              }),
            ),
            if (_selectedPaymentMethod == 'cash') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedFarePaidBy,
                decoration: const InputDecoration(labelText: 'Fare paid by'),
                style: AppTypography.bodyMd,
                items: const [
                  DropdownMenuItem(
                    value: 'sender',
                    child: Text('Customer (Sender)'),
                  ),
                  DropdownMenuItem(
                    value: 'recipient',
                    child: Text('Recipient'),
                  ),
                ],
                onChanged: (value) => setState(() {
                  if (value != null) _selectedFarePaidBy = value;
                }),
              ),
            ],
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
