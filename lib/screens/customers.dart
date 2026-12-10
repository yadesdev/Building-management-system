import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../bloc/room/room_state.dart';
import '../database/store.dart';
import '../localization/app_localizations.dart';
import '../models/room.dart';
import '../utils/constants.dart';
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

  Future<({List<Room> customers, List<Room> vacant})> _loadDirectory() async {
    final [offices, unassigned] = await Future.wait([
      Store.rooms(),
      Store.unassignedCustomers(),
    ]);
    final customers =
        [...offices.where((office) => office.isOccupied), ...unassigned]..sort(
          (a, b) => a.tenantName!.toLowerCase().compareTo(
            b.tenantName!.toLowerCase(),
          ),
        );
    return (
      customers: customers,
      vacant: offices.where((office) => !office.isOccupied).toList(),
    );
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
        area: target.area,
        rent: target.rent,
        tenantName: customer.tenantName,
        tenantPhone: customer.tenantPhone,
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

  @override
  Widget build(BuildContext context) {
    return BlocListener<RoomBloc, RoomState>(
      listenWhen: (_, current) => current is RoomLoaded,
      listener: (_, _) => setState(() => _directory = _loadDirectory()),
      child: FutureBuilder(
        future: _directory,
        builder: (context, snapshot) {
          final directory = snapshot.data;
          if (snapshot.hasError) {
            return Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _directory = _loadDirectory()),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.tr('retryCustomers')),
              ),
            );
          }
          if (directory == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final query = _search.text.trim().toLowerCase();
          final customers = directory.customers.where((customer) {
            return [
              customer.tenantName,
              customer.tenantPhone,
              customer.tenantEmail,
              customer.code,
            ].whereType<String>().any(
              (value) => value.toLowerCase().contains(query),
            );
          }).toList();

          return LayoutBuilder(
            builder: (context, constraints) => ListView.separated(
              padding: EdgeInsets.all(constraints.maxWidth < 600 ? 12 : 24),
              itemCount: customers.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlobalSearchBar(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        hintText: context.tr('searchCustomers'),
                      ),
                      if (customers.isEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          context.tr(
                            query.isEmpty ? 'noCustomers' : 'noCustomerMatches',
                          ),
                        ),
                      ],
                    ],
                  );
                }
                return _customerCard(customers[index - 1], directory.vacant);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _customerCard(Room customer, List<Room> vacant) {
    final assigned = customer.id != null;
    final contacts = [
      customer.tenantPhone,
      customer.tenantEmail,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' · ');
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xffe8f4ef),
                  foregroundColor: AppColors.primary,
                  child: Icon(Icons.person_outline_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.tenantName!,
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (contacts.isNotEmpty)
                        Text(
                          contacts,
                          style: const TextStyle(color: Colors.black54),
                        ),
                      Text(
                        assigned
                            ? '${context.tr('office')} ${customer.code} · ${customer.block} · ${customer.floor}'
                            : context.tr('customerUnassigned'),
                        style: const TextStyle(color: AppColors.textDark),
                      ),
                      if (assigned &&
                          customer.tenantEndDate?.isNotEmpty == true)
                        Text(
                          '${context.tr('agreementEnds')} · ${customer.tenantEndDate}',
                          style: const TextStyle(color: Colors.black54),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _assign(customer, vacant),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: Text(
                    context.tr(assigned ? 'reassignCustomer' : 'assignOffice'),
                  ),
                ),
                if (assigned) ...[
                  TextButton(
                    onPressed: () => RoomDetailDialog.show(
                      context,
                      roomId: customer.id!,
                      initialRoom: customer,
                    ),
                    child: Text(context.tr('viewOffice')),
                  ),
                  TextButton(
                    onPressed: () => _endAgreement(customer),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xffb91c1c),
                    ),
                    child: Text(context.tr('endCustomerAgreement')),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
