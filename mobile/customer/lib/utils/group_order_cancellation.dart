import 'package:flutter/material.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/services/language_service.dart';

Future<bool> confirmGroupOrderCancellation(
  BuildContext context,
  ShipmentGroup group,
) async {
  if (!group.isCancellable) return false;
  final isArabic = LanguageService.isArabic;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(isArabic ? 'إلغاء الطلب المجمع؟' : 'Cancel group order?'),
          content: Text(
            isArabic
                ? 'سيؤدي ذلك إلى إلغاء الطلب المجمع وجميع المحطات المتبقية.'
                : 'This cancels the group order and all of its remaining stops.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(isArabic ? 'الاحتفاظ بالطلب' : 'Keep order'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(isArabic ? 'متابعة' : 'Continue'),
            ),
          ],
        ),
      ) ??
      false;
}

Future<ShipmentGroup?> cancelGroupOrderWithFeeConfirmation(
  BuildContext context,
  ShipmentGroupService service,
  String groupId,
) async {
  try {
    return await service.cancelGroup(groupId: groupId);
  } on ShipmentGroupException catch (error) {
    if (error.code != 'CANCEL_FEE') rethrow;
    if (!context.mounted) return null;

    final isArabic = LanguageService.isArabic;
    final fee = error.details?['fee']?.toString();
    final perStop = error.details?['feePerStop']?.toString();
    final stops = error.details?['stops']?.toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isArabic ? 'رسوم الإلغاء' : 'Cancellation fee'),
        content: Text(
          isArabic
              ? 'تبلغ رسوم الإلغاء ${fee ?? 'المبلغ المحدد من الخادم'}'
                    '${perStop == null ? '' : ' ($perStop لكل محطة)'}'
                    '${stops == null ? '' : ' لعدد $stops محطة'}. هل تريد المتابعة؟'
              : 'Cancelling now costs ${fee ?? 'an amount returned by the server'}'
                    '${perStop == null ? '' : ' ($perStop per stop)'}'
                    '${stops == null ? '' : ' for $stops stops'}. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(isArabic ? 'الاحتفاظ بالطلب' : 'Keep order'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              isArabic ? 'أوافق على الرسوم والإلغاء' : 'Accept fee and cancel',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return null;
    return service.cancelGroup(groupId: groupId, acceptFee: true);
  }
}
