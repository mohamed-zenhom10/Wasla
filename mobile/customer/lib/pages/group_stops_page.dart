import 'package:flutter/material.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/stop_details_page.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';

class GroupStopsPage extends StatefulWidget {
  const GroupStopsPage({
    super.key,
    required this.groupId,
    required this.onComplete,
    this.initialStops = const [],
  });

  final String groupId;
  final ValueChanged<List<GroupStop>> onComplete;
  final List<GroupStop> initialStops;

  @override
  State<GroupStopsPage> createState() => _GroupStopsPageState();
}

class _GroupStopsPageState extends State<GroupStopsPage> {
  final _service = ShipmentGroupService();
  late List<GroupStop> _stops;

  @override
  void initState() {
    super.initState();
    _stops = List.from(widget.initialStops);
    _loadStops();
  }

  Future<void> _loadStops() async {
    try {
      final group = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      setState(() {
        _stops = group.stops;
      });
    } catch (e) {
      if (!mounted) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load stops: ${_getErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _addStop() async {
    final result = await Navigator.of(context).push<GroupStop>(
      MaterialPageRoute(
        builder: (_) => StopDetailsPage(
          groupId: widget.groupId,
          isEditing: false,
          onSave: (stop) => stop,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops.add(result);
      });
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
          onSave: (stop) => stop,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops[index] = result;
      });
    }
  }

  Future<void> _removeStop(int index) async {
    final stop = _stops[index];
    try {
      await _service.deleteStop(groupId: widget.groupId, stopId: stop.id!);
      if (!mounted) return;
      setState(() {
        _stops.removeAt(index);
        // Re-sequence remaining stops using sequence field
        for (int i = 0; i < _stops.length; i++) {
          _stops[i] = _stops[i].copyWith(sequence: i + 1);
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove stop: ${_getErrorMessage(e)}')),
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
    // Re-order all stops locally using sequence field
    for (int i = 0; i < newStops.length; i++) {
      newStops[i] = newStops[i].copyWith(sequence: i + 1);
    }

    setState(() {
      _stops = newStops;
    });

    // Persist the new order to the server via individual stop updates
    try {
      for (int i = 0; i < newStops.length; i++) {
        await _service.updateStop(
          groupId: widget.groupId,
          stopId: newStops[i].id!,
          stop: newStops[i],
        );
      }
    } catch (e) {
      if (!mounted) return;
      // Revert on failure - reload from server
      _loadStops();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reorder stops: ${_getErrorMessage(e)}')),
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

  String _getErrorMessage(dynamic error) {
    if (error is ShipmentGroupException) {
      return error.message;
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    return CargoPageScaffold(
      title: 'Group Stops',
      step: 0,
      buttonText: 'Continue',
      onContinue: _submit,
      child: ReorderableListView(
        onReorderItem: (int oldIndex, int newIndex) {
          // Adjust newIndex for the item being removed (deprecated onReorder adjusted automatically)
          if (oldIndex < newIndex) {
            newIndex -= 1;
          }
          _reorderStops(oldIndex, newIndex);
        },
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          for (int i = 0; i < _stops.length; i++)
            _StopCard(
              key: ValueKey(_stops[i].id ?? '_add_stop'),
              index: i,
              stop: _stops[i],
              onEdit: () => _editStop(i),
              onRemove: () => _removeStop(i),
            ),
          _AddStopCard(
            key: const ValueKey('add_stop'),
            onTap: _addStop,
          ),
        ],
      ),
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
                      style: AppTypography.bodySm.copyWith(color: AppColors.gray),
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
              child: const Icon(
                Icons.add,
                color: AppColors.accent,
                size: 20,
              ),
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