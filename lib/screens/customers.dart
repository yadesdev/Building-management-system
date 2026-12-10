import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../bloc/room/room_state.dart';
import '../database/store.dart';
import '../localization/app_localizations.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../utils/constants.dart';
import '../utils/date_helpers.dart';
import '../widgets/rent_payment_status.dart';
import '../widgets/room_detail_dialog.dart';
import '../widgets/search_bar.dart';
import '../widgets/tenant_dialog.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  late var _directory = _loadDirectory();

  Future<
    ({
      List<Room> customers,
      List<Room> vacant,
      Map<int, Payment> latestPayments,
    })
  >
  _loadDirectory() async {
    final (offices, unassigned, payments) = await (
      Store.rooms(),
      Store.unassignedCustomers(),
      Store.allPayments(),
    ).wait;
    final customers =
        [...offices.where((office) => office.isOccupied), ...unassigned]..sort(
          (a, b) => a.tenantName!.toLowerCase().compareTo(
            b.tenantName!.toLowerCase(),
          ),
        );
    final latestPayments = <int, Payment>{};
    final assigned = {for (final office in offices) office.id: office};
    for (final payment in payments) {
      final office = assigned[payment.roomId];
      if (office != null && payment.confirmsLastPaymentFor(office)) {
        latestPayments.putIfAbsent(payment.roomId, () => payment);
      }
    }
    return (
      latestPayments: latestPayments,
      customers: customers,
      vacant: offices.where((office) => !office.isOccupied).toList(),
    );
  }

  void _refreshDirectory() {
    final directory = _loadDirectory();
    setState(() {
      _directory = directory;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _endAgreement(Room customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('endCustomerAgreement')),
        content: Text(
          context
              .tr('confirmEndCustomerAssignment')
              .replaceAll('{office}', customer.code)
              .replaceAll('{customer}', customer.tenantName!),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('endCustomerAgreement')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<RoomBloc>().add(
      RoomChangeCustomerAssignment(customer: customer),
    );
  }

  Future<void> _deleteCustomer(Room customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('deleteCustomer')),
        content: Text(
          context
              .tr(
                customer.id == null
                    ? 'confirmDeleteCustomer'
                    : 'confirmDeleteAssignedCustomer',
              )
              .replaceAll('{office}', customer.code)
              .replaceAll('{customer}', customer.tenantName!),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: Text(context.tr('deleteCustomer')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<RoomBloc>().add(RoomDeleteCustomer(customer: customer));
  }

  Future<void> _assign(Room customer, List<Room> vacant) async {
    if (vacant.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('noVacantOffices'))));
      return;
    }

    Room? selection;
    final target = await showDialog<Room>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(context.tr('chooseVacantOffice')),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (customer.id != null) ...[
                Text(
                  context
                      .tr('reassignCustomerDescription')
                      .replaceAll('{office}', customer.code),
                ),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<Room>(
                isExpanded: true,
                decoration: InputDecoration(labelText: context.tr('office')),
                items: [
                  for (final office in vacant)
                    DropdownMenuItem(
                      value: office,
                      child: Text(
                        '${office.code} · ${office.block} · ${office.floor}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (office) => update(() => selection = office),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: selection == null
                  ? null
                  : () => Navigator.pop(dialogContext, selection),
              child: Text(context.tr('continueAssignment')),
            ),
          ],
        ),
      ),
    );
    if (target == null || !mounted) return;
    final agreement = await TenantDialog.show(
      context,
      newAgreement: true,
      room: Room(
        code: target.code,
        block: target.block,
        floor: target.floor,
        area: target.areaValue,
        rent: target.rentValue,
        tenantName: customer.tenantName,
        tenantPhone: customer.tenantPhone,
        tenantAlternatePhone: customer.tenantAlternatePhone,
        tenantEmail: customer.tenantEmail,
        tenantIdNumber: customer.tenantIdNumber,
        identityPath: customer.identityPath,
        notes: customer.notes,
      ),
    );
    if (agreement == null || !mounted) return;
    context.read<RoomBloc>().add(
      RoomChangeCustomerAssignment(
        customer: customer,
        targetRoomId: target.id!,
        agreement: agreement,
      ),
    );
  }

  Future<void> _recordRent(
    Room customer, {
    required int months,
    required bool paid,
  }) async {
    final amount = paid ? customer.rent * months : 0.0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr(paid ? 'paid' : 'notPaid')),
        content: Text(
          paid
              ? '${customer.tenantName} · ${rentMonthsLabel(context, months)} · ${amount.toStringAsFixed(2)}'
              : context.tr('confirmRentUnpaid'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr(paid ? 'paid' : 'notPaid')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<RoomBloc>().add(
      RoomRecordPayment(
        roomId: customer.id!,
        tenantName: customer.tenantName!,
        amount: amount,
        paidDate: DateHelpers.formatDate(DateHelpers.today()),
        periodMonths: months,
        isPaid: paid,
        expectedRoom: customer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<RoomBloc, RoomState>(
      listenWhen: (_, current) => current is RoomLoaded,
      listener: (_, _) => _refreshDirectory(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = constraints.maxWidth < 600 ? 12.0 : 24.0;
          return ColoredBox(
            color: AppColors.lightSurface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.borderColor),
                    ),
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GlobalSearchBar(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      hintText: context.tr('searchCustomers'),
                    ),
                  ),
                ),
                Expanded(
                  child: FutureBuilder(
                    future: _directory,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: TextButton.icon(
                            onPressed: _refreshDirectory,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(context.tr('retryCustomers')),
                          ),
                        );
                      }
                      final directory = snapshot.data;
                      if (directory == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final query = _search.text.trim().toLowerCase();
                      final customers = directory.customers
                          .where(
                            (customer) =>
                                [
                                  customer.tenantName,
                                  customer.tenantPhone,
                                  customer.tenantAlternatePhone,
                                  customer.tenantEmail,
                                  customer.code,
                                ].whereType<String>().any(
                                  (value) =>
                                      value.toLowerCase().contains(query),
                                ),
                          )
                          .toList();

                      if (customers.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: EdgeInsets.all(gutter),
                            child: Text(
                              context.tr(
                                query.isEmpty
                                    ? 'noCustomers'
                                    : 'noCustomerMatches',
                              ),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        );
                      }

                      final compact = constraints.maxWidth < 720;
                      return Column(
                        children: [
                          if (!compact)
                            ColoredBox(
                              color: const Color(0xffedf4f1),
                              child: _tableRow(
                                cells: [
                                  _columnLabel('customerTab'),
                                  _columnLabel('customerContact'),
                                  _columnLabel('office'),
                                  _columnLabel('agreementEnds'),
                                  _columnLabel('payment'),
                                  _columnLabel('customerDetailsStatus'),
                                ],
                                leading: const SizedBox(width: 36),
                                actions: const SizedBox(width: 48),
                              ),
                            ),
                          Expanded(
                            child: ListView.separated(
                              padding: EdgeInsets.zero,
                              itemCount: customers.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: AppColors.borderColor,
                              ),
                              itemBuilder: (context, index) => _customerRow(
                                customers[index],
                                directory.vacant,
                                directory.latestPayments[customers[index].id],
                                compact: compact,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _columnLabel(String key) => Text(
    context.tr(key),
    style: const TextStyle(
      color: AppColors.textDark,
      fontWeight: FontWeight.w700,
      fontSize: 13,
    ),
  );

  Widget _tableRow({
    required Widget leading,
    required List<Widget> cells,
    required Widget actions,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      children: [
        leading,
        const SizedBox(width: 10),
        for (final (index, cell) in cells.indexed)
          Expanded(
            flex: index == 3 ? 2 : 3,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: cell,
            ),
          ),
        actions,
      ],
    ),
  );

  Widget _detailsProgress(Room customer, {required bool hasPrimaryPhone}) {
    final assigned = customer.id != null;
    final start = customer.startDateParsed;
    final end = customer.endDateParsed;
    final checks = [
      ('phone', hasPrimaryPhone),
      if (assigned) ...[
        ('startDate', start != null),
        ('endDate', end != null && (start == null || end.isAfter(start))),
        ...customer.officeDetailChecks,
      ],
    ];
    final missing = checks.where((check) => !check.$2).map((check) => check.$1);
    final completed = checks.length - missing.length;
    final progress = completed / checks.length;
    final complete = missing.isEmpty;
    final (status, color, trackColor, icon) = complete
        ? (
            'customerDetailsComplete',
            AppColors.successColor,
            const Color(0xffe8f4ef),
            Icons.check_rounded,
          )
        : completed == 0
        ? (
            'customerDetailsNotStarted',
            const Color(0xffb91c1c),
            const Color(0xfffecaca),
            Icons.priority_high_rounded,
          )
        : (
            'customerDetailsInProgress',
            const Color(0xff92400e),
            const Color(0xfffde68a),
            Icons.hourglass_bottom_rounded,
          );
    final indicator = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 21,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                  color: color,
                  backgroundColor: trackColor,
                ),
                Icon(icon, size: 13, color: color),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(status),
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(fontSize: 12, color: AppColors.textDark),
              ),
            ],
          ),
        ),
      ],
    );
    return complete
        ? indicator
        : Tooltip(
            message: missing.map(context.tr).join(' · '),
            triggerMode: TooltipTriggerMode.tap,
            child: indicator,
          );
  }

  Widget _customerRow(
    Room customer,
    List<Room> vacant,
    Payment? payment, {
    required bool compact,
  }) {
    final assigned = customer.id != null;
    final covered = customer.isRentCovered(hasRecordedPayment: payment != null);
    final paymentStatus = RentPaymentStatus(room: customer, payment: payment);
    final phone = customer.tenantPhone?.trim() ?? '';
    final alternate = customer.tenantAlternatePhone?.trim() ?? '';
    final email = customer.tenantEmail?.trim() ?? '';
    final end = customer.tenantEndDate?.trim() ?? '';
    final name = Text(
      customer.tenantName!,
      style: const TextStyle(
        color: AppColors.textDark,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    );
    final office = Text(
      assigned
          ? [
              customer.code,
              if (customer.location.isNotEmpty) customer.location,
            ].join(' · ')
          : context.tr('customerUnassigned'),
      style: TextStyle(
        color: assigned ? AppColors.primary : Colors.black54,
        fontWeight: FontWeight.w600,
      ),
    );
    final contacts = [
      if (phone.isNotEmpty) phone,
      if (alternate.isNotEmpty) '${context.tr('alternatePhone')} · $alternate',
      if (email.isNotEmpty) email,
    ];
    final detailsProgress = _detailsProgress(
      customer,
      hasPrimaryPhone: phone.isNotEmpty,
    );
    final actions = MenuAnchor(
      builder: (context, controller, _) => IconButton(
        tooltip: MaterialLocalizations.of(context).showMenuTooltip,
        icon: const Icon(Icons.more_horiz_rounded),
        style: IconButton.styleFrom(
          foregroundColor: AppColors.primary,
          hoverColor: const Color(0xffe8f4ef),
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
        if (assigned && !covered) ...[
          for (final months in const [1, 3])
            MenuItemButton(
              leadingIcon: const Icon(Icons.payments_outlined),
              onPressed: () =>
                  _recordRent(customer, months: months, paid: true),
              child: Text(
                '${context.tr('paid')} · ${rentMonthsLabel(context, months)}',
              ),
            ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.money_off_outlined),
            onPressed: () => _recordRent(customer, months: 1, paid: false),
            child: Text(context.tr('notPaid')),
          ),
        ],
        MenuItemButton(
          leadingIcon: const Icon(Icons.swap_horiz_rounded),
          onPressed: () => _assign(customer, vacant),
          child: Text(
            context.tr(assigned ? 'reassignCustomer' : 'assignOffice'),
          ),
        ),
        if (assigned) ...[
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined),
            onPressed: () => RoomDetailDialog.show(
              context,
              roomId: customer.id!,
              initialRoom: customer,
              showCustomerDetails: true,
            ),
            child: Text(context.tr('viewCustomerDetails')),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.meeting_room_outlined),
            onPressed: () => RoomDetailDialog.show(
              context,
              roomId: customer.id!,
              initialRoom: customer,
            ),
            child: Text(context.tr('viewOffice')),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.event_busy_outlined),
            onPressed: () => _endAgreement(customer),
            child: Text(context.tr('endCustomerAgreement')),
          ),
        ],
        MenuItemButton(
          leadingIcon: const Icon(Icons.delete_outline),
          style: MenuItemButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => _deleteCustomer(customer),
          child: Text(context.tr('deleteCustomer')),
        ),
      ],
    );

    return ColoredBox(
      color: Colors.white,
      child: _tableRow(
        leading: const CircleAvatar(
          radius: 18,
          backgroundColor: Color(0xffe8f4ef),
          foregroundColor: AppColors.primary,
          child: Icon(Icons.person_outline_rounded, size: 20),
        ),
        cells: compact
            ? [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    name,
                    office,
                    for (final contact in contacts) Text(contact),
                    if (assigned && end.isNotEmpty)
                      Text('${context.tr('agreementEnds')} · $end'),
                    if (assigned) paymentStatus,
                    detailsProgress,
                  ],
                ),
              ]
            : [
                name,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    if (contacts.isEmpty) const Text('—'),
                    for (final contact in contacts) Text(contact),
                  ],
                ),
                office,
                Text(assigned && end.isNotEmpty ? end : '—'),
                paymentStatus,
                detailsProgress,
              ],
        actions: actions,
      ),
    );
  }
}
