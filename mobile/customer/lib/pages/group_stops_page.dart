import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:main/components/app_page_header.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/location_picker_page.dart';
import 'package:main/theme/app_theme.dart';

class GroupStopsPage extends StatefulWidget {
  const GroupStopsPage({
    super.key,
    required this.onComplete,
    this.initialStops = const [],
  });

  final ValueChanged<List<GroupStop>> onComplete;
  final List<GroupStop> initialStops;

  @override
  State<GroupStopsPage> createState() => _GroupStopsPageState();
}

class _GroupStopsPageState extends State<GroupStopsPage> {
  late List<GroupStop> _stops;

  @override
  void initState() {
    super.initState();
    _stops = List.from(widget.initialStops);
    // Ensure sequences are correct
    for (int i = 0; i < _stops.length; i++) {
      if (_stops[i].sequence != i + 1) {
        _stops[i] = _stops[i].copyWith(sequence: i + 1);
      }
    }
  }

  Future<void> _addStop() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Stop ${_stops.length + 1} Location',
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops.add(GroupStop(
          id: 'stop_${DateTime.now().millisecondsSinceEpoch}',
          address: result.address,
          latitude: result.point.latitude,
          longitude: result.point.longitude,
          sequence: _stops.length + 1,
        ));
      });
    }
  }

  Future<void> _editStop(int index) async {
    final stop = _stops[index];
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Stop ${index + 1} Location',
          initialPoint: LatLng(stop.latitude, stop.longitude),
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _stops[index] = stop.copyWith(
          address: result.address,
          latitude: result.point.latitude,
          longitude: result.point.longitude,
        );
      });
    }
  }

  void _removeStop(int index) {
    setState(() {
      _stops.removeAt(index);
      // Re-sequence remaining stops
      for (int i = 0; i < _stops.length; i++) {
        _stops[i] = _stops[i].copyWith(sequence: i + 1);
      }
    });
  }

  void _reorderStops(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    setState(() {
      final stop = _stops.removeAt(oldIndex);
      _stops.insert(newIndex, stop);
      // Re-sequence all stops
      for (int i = 0; i < _stops.length; i++) {
        _stops[i] = _stops[i].copyWith(sequence: i + 1);
      }
    });
  }

  void _submit() {
    if (_stops.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one stop')),
      );
      return;
    }
    widget.onComplete(_stops);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Group Stops',
              trailing: TextButton(
                onPressed: _submit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.darkGreen,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Continue',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.darkGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ReorderableListView(
                onReorder: (oldIndex, newIndex) {
                  // Adjust newIndex for the item being removed
                  if (oldIndex < newIndex) {
                    newIndex -= 1;
                  }
                  _reorderStops(oldIndex, newIndex);
                },
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                children: [
                  for (int i = 0; i < _stops.length; i++)
                    _StopCard(
                      key: ValueKey(_stops[i].id),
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
            ),
          ],
        ),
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