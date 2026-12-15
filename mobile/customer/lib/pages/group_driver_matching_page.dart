import 'dart:async';

import 'package:flutter/material.dart';
import 'package:main/components/customer_tracking_map.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/group_details_page.dart';
import 'package:main/pages/group_tracking_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/utils/group_order_cancellation.dart';

class GroupDriverMatchingPage extends StatefulWidget {
  const GroupDriverMatchingPage({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupDriverMatchingPage> createState() =>
      _GroupDriverMatchingPageState();
}

class _GroupDriverMatchingPageState extends State<GroupDriverMatchingPage> {
  final _service = ShipmentGroupService();
  ShipmentGroup? _group;
  Timer? _timer;
  String? _error;
  bool _isCancelling = false;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!mounted || _isCancelling || _isRefreshing) return;
    _isRefreshing = true;
    try {
      final group = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      setState(() {
        _group = group;
        if (!silent) _error = null;
      });
      if (group.status == 'driver_assigned') {
        _openGroupDetails();
      } else if (group.status == 'in_progress') {
        _openGroupTracking();
      } else if (group.status == 'cancelled' || group.status == 'delivered') {
        _openGroupDetails();
      }
    } on ShipmentGroupException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _isRefreshing = false;
    }
  }

  void _openGroupDetails() {
    _timer?.cancel();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GroupDetailsPage(groupId: widget.groupId),
      ),
    );
  }

  void _openGroupTracking() {
    _timer?.cancel();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GroupTrackingPage(groupId: widget.groupId),
      ),
    );
  }

  Future<void> _cancelGroup() async {
    final group = _group;
    if (group == null || _isCancelling || !group.isCancellable) return;
    final confirmed = await confirmGroupOrderCancellation(context, group);
    if (!confirmed || !mounted) return;

    setState(() {
      _isCancelling = true;
      _error = null;
    });
    try {
      final cancelled = await cancelGroupOrderWithFeeConfirmation(
        context,
        _service,
        group.id,
      );
      if (cancelled == null || !mounted) return;
      _timer?.cancel();
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
        (_) => false,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _text('Group Order cancelled.', 'تم إلغاء الطلب المجمع.'),
          ),
        ),
      );
    } on ShipmentGroupException catch (error) {
      if (!mounted) return;
      final message = error.code == 'CARGO_LOADED'
          ? _text(
              'The cargo has been loaded. Please contact support to cancel this order.',
              'تم تحميل البضائع. يرجى التواصل مع الدعم لإلغاء الطلب.',
            )
          : error.message;
      setState(() => _error = message);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  void _explainEditRestriction() {
    final message = _text(
      'Editing is not supported while this Group Order is searching for a driver.',
      'لا يمكن تعديل هذا الطلب المجمع أثناء البحث عن سائق.',
    );
    setState(() => _error = message);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _goToHome() {
    _timer?.cancel();
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  String _text(String english, String arabic) =>
      LanguageService.isArabic ? arabic : english;

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;
    final group = _group;

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _isCancelling ? null : _goToHome,
                      tooltip: _text('Back', 'رجوع'),
                      icon: const Icon(Icons.arrow_back, size: 24),
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      group == null
                          ? _text('Group Order', 'الطلب المجمع')
                          : '${_text('Group Order', 'الطلب المجمع')} #${group.id}',
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    _text('Finding your driver', 'جارٍ البحث عن سائق'),
                    style: AppTypography.headingMd,
                  ),
                ),
              ),
              SizedBox(
                height: 300,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: group == null
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.accent,
                          ),
                        )
                      : CustomerTrackingMap.forGroup(group: group, height: 300),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _text(
                                'Finding the best driver for you...',
                                'جارٍ العثور على أفضل سائق لك...',
                              ),
                              style: AppTypography.headingSm,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _text(
                          'Checking available verified trucks near the pickup location.',
                          'جارٍ البحث عن شاحنات موثوقة بالقرب من موقع الاستلام.',
                        ),
                        style: AppTypography.bodyMd,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: AppColors.accent),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.light,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _InfoRow(
                              label: _text(
                                'Estimated match time',
                                'وقت المطابقة المتوقع',
                              ),
                              value: _text('Not available', 'غير متاح'),
                            ),
                            const SizedBox(height: 10),
                            _InfoRow(
                              label: _text('Saved total', 'الإجمالي المحفوظ'),
                              value:
                                  group?.acceptedPrice?.customerAmount ??
                                  _text('Not available', 'غير متاح'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: _isCancelling ? null : _cancelGroup,
                        child: Text(
                          _isCancelling
                              ? _text('Cancelling...', 'جارٍ الإلغاء...')
                              : _text('Cancel', 'إلغاء'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _isCancelling
                            ? null
                            : _explainEditRestriction,
                        child: Text(_text('Edit', 'تعديل')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _isCancelling ? null : _goToHome,
                        child: Text(_text('Go to Home', 'العودة للرئيسية')),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTypography.bodyMd)),
        Text(
          value,
          style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
