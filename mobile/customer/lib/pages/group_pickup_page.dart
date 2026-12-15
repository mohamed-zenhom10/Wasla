import 'package:flutter/material.dart';
import 'package:country_code_picker/country_code_picker.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/services/international_phone_number.dart';
import 'package:main/theme/app_theme.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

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

  final ValueChanged<
    (GroupPickup, int, String, String, String, DateTime?, String?, String?)
  >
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

class _PickupTypeChip extends StatelessWidget {
  const _PickupTypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.borderLight,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.bodyMd.copyWith(
            color: selected ? AppColors.white : AppColors.darkGreen,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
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
  final _payerNameController = TextEditingController();
  late final TextEditingController _payerPhoneController;
  IsoCode _payerPhoneCountry = IsoCode.EG;

  @override
  void initState() {
    super.initState();
    _selectedPaymentMethod = widget.initialPaymentMethod;
    _selectedFarePaidBy = widget.initialFarePaidBy;
    _pickupType = widget.initialPickupType;
    _scheduledAt = widget.initialPickupAt;
    _payerPhoneController = TextEditingController();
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
    _payerNameController.dispose();
    _payerPhoneController.dispose();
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
    if (_pickupType == 'scheduled') {
      final now = DateTime.now();
      final leadTime = now.add(const Duration(minutes: 30));
      if (_scheduledAt!.isBefore(leadTime)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose a pickup time at least 30 minutes from now.'),
          ),
        );
        return;
      }
      if (_scheduledAt!.isAfter(now.add(const Duration(days: 30)))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Scheduled pickup must be within the next 30 days.'),
          ),
        );
        return;
      }
    }
    if (_selectedPaymentMethod == 'cash' &&
        _selectedFarePaidBy == 'recipient') {
      if (_payerNameController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter the recipient-payer name')),
        );
        return;
      }
      if (InternationalPhoneNumber.parse(
            _payerPhoneController.text,
            _payerPhoneCountry,
          ) ==
          null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Enter a valid recipient-payer phone number with country code',
            ),
          ),
        );
        return;
      }
    }

    final payerPhone =
        _selectedPaymentMethod == 'cash' && _selectedFarePaidBy == 'recipient'
        ? InternationalPhoneNumber.toE164(
            _payerPhoneController.text,
            _payerPhoneCountry,
          )
        : null;

    widget.onComplete((
      pickup,
      _helpersCount,
      _selectedPaymentMethod,
      _selectedFarePaidBy,
      _pickupType,
      _pickupType == 'scheduled' ? _scheduledAt : null,
      _selectedPaymentMethod == 'cash' && _selectedFarePaidBy == 'recipient'
          ? _payerNameController.text.trim()
          : null,
      payerPhone,
    ));
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final leadTime = now.add(const Duration(minutes: 30));
    final initial = _scheduledAt?.isBefore(now) == true
        ? leadTime
        : _scheduledAt ?? leadTime;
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
            TextFormField(
              key: const ValueKey('group-helpers-count'),
              controller: _helpersCountController,
              keyboardType: TextInputType.number,
              style: AppTypography.bodyMd,
              textAlign: TextAlign.start,
              textDirection: TextDirection.ltr,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.light,
                hintText: '0',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                helperText: 'You can choose up to 10 helpers',
                helperStyle: AppTypography.bodyXs.copyWith(
                  color: AppColors.gray,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              validator: (value) {
                final count = int.tryParse((value ?? '').trim());
                if (count == null || count < 0 || count > 10) {
                  return 'Helpers must be between 0 and 10';
                }
                return null;
              },
              onChanged: (value) {
                final count = int.tryParse(value.trim());
                if (count == null) return;
                final clamped = count < 0 ? 0 : (count > 10 ? 10 : count);
                if (clamped != count) {
                  _helpersCountController.text = clamped.toString();
                  _helpersCountController.selection = TextSelection.collapsed(
                    offset: _helpersCountController.text.length,
                  );
                }
                setState(() => _helpersCount = clamped);
              },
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
            Row(
              children: [
                Expanded(
                  child: _PickupTypeChip(
                    label: 'Now',
                    selected: _pickupType == 'now',
                    onTap: () => setState(() => _pickupType = 'now'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickupTypeChip(
                    label: 'Schedule',
                    selected: _pickupType == 'scheduled',
                    onTap: () => setState(() => _pickupType = 'scheduled'),
                  ),
                ),
              ],
            ),
            if (_pickupType == 'scheduled') ...[
              const SizedBox(height: 16),
              InkWell(
                onTap: _pickSchedule,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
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
                          _scheduledAt == null
                              ? 'Choose pickup date and time'
                              : '${_scheduledAt!.day}/${_scheduledAt!.month}/${_scheduledAt!.year} '
                                    '${TimeOfDay.fromDateTime(_scheduledAt!).format(context)}',
                          style: AppTypography.bodyMd,
                        ),
                      ),
                    ],
                  ),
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
                  DropdownMenuItem(value: 'sender', child: Text('Sender')),
                  DropdownMenuItem(
                    value: 'recipient',
                    child: Text('Recipient'),
                  ),
                ],
                onChanged: (value) => setState(() {
                  if (value != null) _selectedFarePaidBy = value;
                }),
              ),
              if (_selectedFarePaidBy == 'recipient') ...[
                const SizedBox(height: 12),
                CargoTextField(
                  controller: _payerNameController,
                  label: 'Recipient-payer name',
                  hint: 'Enter payer name',
                  validator: (value) {
                    if (_selectedFarePaidBy == 'recipient' &&
                        (value ?? '').trim().isEmpty) {
                      return 'Enter the recipient-payer name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.light,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Row(
                    children: [
                      CountryCodePicker(
                        initialSelection: _payerPhoneCountry.name,
                        favorite: const ['+20', 'US'],
                        countryFilter: IsoCode.values
                            .map((isoCode) => isoCode.name)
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
                          final isoCode = country.code;
                          if (isoCode == null) return;
                          final matched = IsoCode.values
                              .where((iso) => iso.name == isoCode)
                              .toList();
                          if (matched.isEmpty) return;
                          setState(() => _payerPhoneCountry = matched.first);
                        },
                      ),
                      Container(
                        width: 1,
                        height: 28,
                        color: AppColors.borderLight,
                      ),
                      Expanded(
                        child: TextFormField(
                          controller: _payerPhoneController,
                          keyboardType: TextInputType.phone,
                          style: AppTypography.bodyMd,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9\s()-]'),
                            ),
                          ],
                          validator: (value) {
                            if (_selectedFarePaidBy == 'recipient' &&
                                InternationalPhoneNumber.parse(
                                      value ?? '',
                                      _payerPhoneCountry,
                                    ) ==
                                    null) {
                              return 'Enter a valid recipient-payer phone number';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            hintText: 'Recipient-payer phone',
                            hintStyle: AppTypography.bodySm.copyWith(
                              color: AppColors.gray,
                            ),
                            border: InputBorder.none,
                            isDense: true,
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
