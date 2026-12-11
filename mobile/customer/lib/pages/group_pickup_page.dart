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
  });

  final ValueChanged<GroupPickup> onComplete;
  final GroupPickup? initialPickup;

  @override
  State<GroupPickupPage> createState() => _GroupPickupPageState();
}

class _GroupPickupPageState extends State<GroupPickupPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _notesController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientPhoneController = TextEditingController();

  String _pickupType = 'now';
  DateTime? _scheduledAt;
  TimeOfDay? _scheduledTime;
  LatLng? _pickupPoint;
  String? _zoneId;

  @override
  void initState() {
    super.initState();
    if (widget.initialPickup != null) {
      _addressController.text = widget.initialPickup!.address;
      _notesController.text = widget.initialPickup!.notes ?? '';
      _recipientNameController.text = widget.initialPickup!.recipientName ?? '';
      _recipientPhoneController.text = widget.initialPickup!.recipientPhone ?? '';
      _pickupType = widget.initialPickup!.pickupType;
      _scheduledAt = widget.initialPickup!.pickupAt;
      _pickupPoint = LatLng(
        widget.initialPickup!.latitude,
        widget.initialPickup!.longitude,
      );
      _zoneId = widget.initialPickup!.zoneId;
      if (_scheduledAt != null) {
        _scheduledTime = TimeOfDay.fromDateTime(_scheduledAt!);
      }
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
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
        // Note: PickedLocation doesn't have zoneId yet, will need to add it
        _zoneId = null;
      });
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.light(primary: AppColors.accent),
        ),
        child: child!,
      ),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: _scheduledTime ?? TimeOfDay.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.light(primary: AppColors.accent),
        ),
        child: child!,
      ),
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
      _scheduledTime = time;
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
    if (_pickupType == 'scheduled' && _scheduledAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a pickup time')),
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
      pickupAt: _pickupType == 'scheduled' ? _scheduledAt : null,
      pickupType: _pickupType,
      recipientName: _recipientNameController.text.trim().isEmpty
          ? null
          : _recipientNameController.text.trim(),
      recipientPhone: _recipientPhoneController.text.trim().isEmpty
          ? null
          : _recipientPhoneController.text.trim(),
    );

    widget.onComplete(pickup);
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
            const SizedBox(height: 16),
            Text(
              'Pickup Type',
              style: AppTypography.labelMd,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _PickupTypeChip(
                    label: 'Now',
                    value: 'now',
                    selected: _pickupType == 'now',
                    onTap: () => setState(() => _pickupType = 'now'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickupTypeChip(
                    label: 'Scheduled',
                    value: 'scheduled',
                    selected: _pickupType == 'scheduled',
                    onTap: () => setState(() => _pickupType = 'scheduled'),
                  ),
                ),
              ],
            ),
            if (_pickupType == 'scheduled') ...[
              const SizedBox(height: 16),
              Text(
                'Select Pickup Time',
                style: AppTypography.labelMd,
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDateTime,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.light,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        color: AppColors.darkGreen,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _scheduledAt != null
                              ? '${_formatDate(_scheduledAt!)} at ${_scheduledTime!.format(context)}'
                              : 'Choose Date & Time',
                          style: _scheduledAt != null
                              ? AppTypography.bodyMd
                              : AppTypography.bodyMd.copyWith(
                                  color: AppColors.gray,
                                ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.darkGreen,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text(
              'Recipient Details (Optional)',
              style: AppTypography.headingSm,
            ),
            const SizedBox(height: 16),
            CargoTextField(
              controller: _recipientNameController,
              label: 'Recipient Name',
              hint: 'Enter recipient name',
              icon: Icons.person_outline,
              keyboardType: TextInputType.name,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            CargoTextField(
              controller: _recipientPhoneController,
              label: 'Recipient Phone',
              hint: 'Enter recipient phone',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            CargoTextField(
              controller: _notesController,
              label: 'Notes (Optional)',
              hint: 'Enter notes',
              icon: Icons.note_outlined,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              maxLines: 3,
            ),
            const SizedBox(height: 24),
            NoticePanel(
              icon: Icons.info_outline,
              text: 'The driver will call the recipient when arriving at the pickup location.',
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

class _PickupTypeChip extends StatelessWidget {
  const _PickupTypeChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.light,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.borderLight,
            width: selected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTypography.bodyMd.copyWith(
              color: selected ? AppColors.white : AppColors.darkGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}