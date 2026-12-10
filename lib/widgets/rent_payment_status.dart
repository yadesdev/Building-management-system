import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../utils/constants.dart';

String rentMonthsLabel(BuildContext context, int months) => context
    .tr(months == 1 ? 'rentOneMonth' : 'leaseMonths')
    .replaceAll('{count}', '$months');

class RentPaymentStatus extends StatelessWidget {
  final Room room;
  final Payment? payment;

  const RentPaymentStatus({super.key, required this.room, this.payment});

  @override
  Widget build(BuildContext context) {
    if (!room.isOccupied) return const Text('—');
    final covered = room.isRentCovered(hasRecordedPayment: payment != null);
    final overdue = room.isPaymentOverdue();
    final (label, foreground, background) = covered
        ? (context.tr('paid'), AppColors.successColor, const Color(0xffe8f4ef))
        : overdue
        ? (
            context.tr('rentOverdue'),
            const Color(0xffb91c1c),
            const Color(0xfffef2f2),
          )
        : (
            context.tr('notPaid'),
            const Color(0xff854d0e),
            const Color(0xfffff7df),
          );
    final dueDate = room.nextPaymentDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              covered
                  ? '$label · ${rentMonthsLabel(context, payment!.periodMonths)}'
                  : label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (dueDate?.isNotEmpty == true)
          Text(
            covered
                ? context.tr('rentPaidUntil').replaceAll('{date}', dueDate!)
                : '${context.tr('paymentDue')} · $dueDate',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
      ],
    );
  }
}
