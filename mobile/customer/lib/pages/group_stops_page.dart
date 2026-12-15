import 'package:flutter/material.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/stop_details_page.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/components/main_button.dart';

class GroupStopsPage extends StatefulWidget {
  const GroupStopsPage({
    super.key,
    required this.groupId,
    required this.onComplete,
    this.initialStops = const [],
    this.initialPickup,
    this.initialHelpersCount = 0,
    this.paymentMethod,
    this.farePaidBy,
    this.recipientPayerName,
    this.recipientPayerPhone,
  });

  final String groupId;
  final ValueChanged<List<GroupStop>> onComplete;
  final List<GroupStop> initialStops;
  final GroupPickup? initialPickup;
  final int initialHelpersCount;
  final String? paymentMethod;
  final String? farePaidBy;
  final String? recipientPayerName;
  final String? recipientPayerPhone;

  @override
  State<GroupStopsPage> createState() => _GroupStopsPageState();
}

class _GroupStopsPageState extends State<GroupStopsPage> {
  final _service = ShipmentGroupService();
  late List<GroupStop> _stops;
  GroupPickup? _pickup;
  int _helpersCount = 0;
  String? _recipientPayerName;
  String? _recipientPayerPhone;
  bool _isLoading = true;
  bool _isSavingDraft = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _stops = List.from(widget.initialStops);
    _pickup = widget.initialPickup;
    _helpersCount = widget.initialHelpersCount;
    _recipientPayerName = widget.recipientPayerName;
    _recipientPayerPhone = widget.recipientPayerPhone;
    _loadStops();
  }

  Future<void> _loadStops() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final group = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      setState(() {
        _stops = group.stops;
        _pickup = group.pickup ?? _pickup;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = _getErrorMessage(e);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load stops: $_error')),
        );
      }
    }
  }

  void _retryLoad() {
    _loadStops();
  }

  Future<void> _addStop() async {
    if (_stops.length >= 5) return;
    final result = await Navigator.of(context).push<GroupStop>(
      MaterialPageRoute(
        builder: (_) => StopDetailsPage(
          groupId: widget.groupId,
          isEditing: false,
          onSave: (stop) => Navigator.of(context).pop(stop),
          paymentMethod: widget.paymentMethod ?? 'cash',
          farePaidBy: widget.farePaidBy ?? 'sender',
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops.add(result);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Stop added successfully')));
    }
  }

  Future<void> _editStop(int index) async {
    final stop = _stops[index];
    final result = await Navigator.of(context).push<GroupStop>(
      MaterialPageRoute(
        builder: (_) => StopDetailsPage(
          groupId: widget.groupId,
          stop: stop,
          isEditing: true,
          onSave: (updatedStop) => Navigator.of(context).pop(updatedStop),
          paymentMethod: widget.paymentMethod ?? 'cash',
          farePaidBy: widget.farePaidBy ?? 'sender',
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops[index] = result;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stop updated successfully')),
      );
    }
  }

  Future<void> _removeStop(int index) async {
    final stop = _stops[index];
    if (stop.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this stop?'),
        content: const Text(
          'This removes the stop from the draft group order. You can add another stop before requesting quotes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep stop'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel stop'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final group = await _service.deleteStop(
        groupId: widget.groupId,
        stopId: stop.id!,
      );
      if (!mounted) return;
      setState(() {
        _stops = group.stops;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stop removed successfully')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove stop: ${_getErrorMessage(e)}'),
          ),
        );
      }
    }
  }

  Future<void> _reorderStops(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final newStops = List<GroupStop>.from(_stops);
    final stop = newStops.removeAt(oldIndex);
    newStops.insert(newIndex, stop);

    setState(() {
      _stops = newStops;
    });

    // Persist the new order to the server using the dedicated reorder endpoint
    try {
      final stopIds = newStops.map((s) => s.id!).toList();
      final group = await _service.reorderStops(
        groupId: widget.groupId,
        stopIds: stopIds,
      );
      if (mounted) setState(() => _stops = group.stops);
    } catch (e) {
      if (!mounted) return;
      // Revert on failure - reload from server
      _loadStops();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to reorder stops: ${_getErrorMessage(e)}'),
        ),
      );
    }
  }

  void _submit() {
    if (_stops.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least two stops')),
      );
      return;
    }
    widget.onComplete(_stops);
  }

  Future<void> _saveAsDraft() async {
    if (_isSavingDraft) return;
    if (_stops.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least two stops before saving a draft'),
        ),
      );
      return;
    }
    setState(() => _isSavingDraft = true);
    try {
      final group = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      if (group.status != 'draft') {
        throw ShipmentGroupException(
          code: 'WRONG_STATUS',
          message: 'This group order is no longer a draft.',
          statusCode: 409,
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Group order saved as draft')),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ShipmentGroupException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save draft: $error')));
      }
    } finally {
      if (mounted) setState(() => _isSavingDraft = false);
    }
  }

  String _getErrorMessage(dynamic error) {
    if (error is ShipmentGroupException) {
      return error.message;
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    return CargoPageScaffold(
      title: 'Group Order',
      step: 0,
      buttonText: 'Continue',
      onContinue: _submit,
      buttonEnabled: _stops.length >= 2,
      isLoading: _isLoading,
      footer: _buildFooter(),
      secondaryButtonText: 'Save as Draft',
      onSecondaryPressed: _isLoading || _isSavingDraft ? null : _saveAsDraft,
      secondaryIsLoading: _isSavingDraft,
      child: _buildBody(),
    );
  }

  Widget _buildFooter() {
    if (_stops.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Text(
            '${_stops.length} / 5 stops added',
            style: AppTypography.bodySm.copyWith(color: AppColors.gray),
          ),
          if (_stops.length >= 2)
            Text(
              'Minimum stops reached. You can continue.',
              style: AppTypography.bodySm.copyWith(color: AppColors.accent),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text('Failed to load group', style: AppTypography.headingSm),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppTypography.bodyMd.copyWith(color: AppColors.gray),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            MainButton(text: 'Retry', onPressed: _retryLoad, borderRadius: 8),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pickup information card
        if (_pickup != null) ...[
          _PickupInfoCard(
            pickup: _pickup!,
            helpersCount: _helpersCount,
            recipientPayerName: _recipientPayerName,
            recipientPayerPhone: _recipientPayerPhone,
          ),
          const SizedBox(height: 24),
        ],
        // Stops section header
        Row(
          children: [
            Text('Stops', style: AppTypography.headingSm),
            const Spacer(),
            Text(
              '${_stops.length} / 5',
              style: AppTypography.bodySm.copyWith(color: AppColors.gray),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Stops list
        if (_stops.isEmpty)
          _EmptyStopsState(onAddStop: _addStop)
        else
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: (int oldIndex, int newIndex) {
              if (oldIndex < newIndex) {
                newIndex -= 1;
              }
              _reorderStops(oldIndex, newIndex);
            },
            padding: EdgeInsets.zero,
            children: [
              for (int i = 0; i < _stops.length; i++)
                _StopCard(
                  key: ValueKey(_stops[i].id ?? 'stop_$i'),
                  index: i,
                  stop: _stops[i],
                  onEdit: () => _editStop(i),
                  onRemove: () => _removeStop(i),
                ),
              _AddStopCard(key: const ValueKey('add_stop'), onTap: _addStop),
            ],
          ),
      ],
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({
    super.key,
    required this.index,
    required this.stop,
    required this.onEdit,
    required this.onRemove,
  });

  final int index;
  final GroupStop stop;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            ReorderableDragStartListener(
              index: index,
              child: Container(
                padding: const EdgeInsets.all(8),
                child: const Icon(
                  Icons.drag_indicator,
                  color: AppColors.gray,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Stop number and address
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: AppTypography.bodySm.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          stop.address,
                          style: AppTypography.bodyMd,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (stop.notes != null && stop.notes!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      stop.notes!,
                      style: AppTypography.bodySm.copyWith(
                        color: AppColors.gray,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            // Actions
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'remove') onRemove();
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 20),
                      SizedBox(width: 8),
                      Text('Edit'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Remove', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
              icon: const Icon(Icons.more_vert, color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddStopCard extends StatelessWidget {
  const _AddStopCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(
            color: AppColors.accent,
            width: 2,
            style: BorderStyle.solid,
          ),
          borderRadius: BorderRadius.circular(12),
          color: AppColors.white,
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add, color: AppColors.accent, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              'Add Stop',
              style: AppTypography.bodyMd.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupInfoCard extends StatelessWidget {
  const _PickupInfoCard({
    required this.pickup,
    required this.helpersCount,
    this.recipientPayerName,
    this.recipientPayerPhone,
  });

  final GroupPickup pickup;
  final int helpersCount;
  final String? recipientPayerName;
  final String? recipientPayerPhone;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.location_on_outlined,
                    color: AppColors.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pickup Location',
                        style: AppTypography.labelMd.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pickup.address,
                        style: AppTypography.bodyMd,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (pickup.notes != null && pickup.notes!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      pickup.notes!,
                      style: AppTypography.bodySm.copyWith(
                        color: AppColors.gray,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.darkGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.people_outline,
                    color: AppColors.darkGreen,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Helpers: $helpersCount',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.darkGreen,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            if (recipientPayerName != null &&
                recipientPayerName!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Recipient payer: $recipientPayerName',
                style: AppTypography.bodySm.copyWith(color: AppColors.gray),
              ),
              if (recipientPayerPhone != null &&
                  recipientPayerPhone!.isNotEmpty)
                Text(
                  recipientPayerPhone!,
                  style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyStopsState extends StatelessWidget {
  const _EmptyStopsState({required this.onAddStop});

  final VoidCallback onAddStop;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_location_outlined,
                color: AppColors.accent,
                size: 40,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Add Your Stops',
              style: AppTypography.headingSm,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Add at least two drop-off locations to create your group order. You can add up to 5 stops.',
              style: AppTypography.bodyMd.copyWith(color: AppColors.gray),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            MainButton(text: 'Add Stop', onPressed: onAddStop, borderRadius: 8),
          ],
        ),
      ),
    );
  }
}
