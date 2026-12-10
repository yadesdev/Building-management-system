import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/auth/auth_bloc.dart';
import '../bloc/auth/auth_event.dart';
import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../bloc/room/room_state.dart';
import '../localization/app_localizations.dart';
import '../utils/constants.dart';
import '../widgets/right_side_sheet.dart';
import '../widgets/room_detail_dialog.dart';
import 'customers.dart';
import 'dashboard.dart';
import 'help.dart';
import 'rooms.dart';
import 'settings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  String _search = '';
  bool _sidebarCollapsed = false;

  String _navLabel(BuildContext context, NavItem item) {
    switch (item.index) {
      case 0:
        return context.tr('dashboard');
      case 1:
        return context.tr('rooms');
      case 2:
        return context.tr('customers');
      case 3:
        return context.tr('settings');
      case 4:
        return context.tr('help');
      default:
        return item.label;
    }
  }

  void _showNotificationsDialog(BuildContext context, List<RoomAlert> alerts) {
    showRightSideSheet<void>(
      context: context,
      width: 520,
      builder: (sheetCtx) => RightSideSheetLayout(
        title: '${context.tr('buildingAlerts')} (${alerts.length})',
        subtitle: context.tr('agreementAndOverdue'),
        icon: Icons.notifications_active_rounded,
        body: alerts.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    context.tr('everythingUpToDate'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: alerts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final alert = alerts[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: alert.color.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: alert.background,
                          child: Icon(
                            alert.type == 'overdue'
                                ? Icons.payments_outlined
                                : Icons.event_busy_rounded,
                            color: alert.color,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                alert.badge,
                                style: TextStyle(
                                  color: alert.color,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                alert.message,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            if (alert.room.id != null) {
                              RoomDetailDialog.show(
                                context,
                                roomId: alert.room.id!,
                                initialRoom: alert.room,
                              );
                            }
                          },
                          child: Text(context.tr('viewOffice')),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => RoomBloc()..add(const RoomLoad(query: '')),
      child: BlocListener<RoomBloc, RoomState>(
        listener: (context, state) {
          if (state is RoomError) {
            if (_tab == 1 &&
                state.localizationKey == 'importSpreadsheetError') {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  state.localizationKey == null
                      ? state.message
                      : context.tr(state.localizationKey!),
                ),
                backgroundColor: AppColors.errorColor,
              ),
            );
          } else if (state is RoomsImported && _tab != 1) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context
                      .tr('officeImportSummary')
                      .replaceAll('{added}', '${state.added}')
                      .replaceAll('{skipped}', '${state.skipped}'),
                ),
              ),
            );
          } else if (state is RoomAdded) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(context.tr('officeAdded'))));
          } else if (state is RoomPaymentRecorded) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('paymentStatusSaved'))),
            );
          } else if (state is RoomCleared) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('officesCleared'))),
            );
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.lightSurface,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 760;
                return Row(
                  children: [
                    _buildSidebar(context, compact: compact),
                    Expanded(
                      child: Column(
                        children: [
                          _buildToolbar(),
                          Expanded(child: _buildTabContent()),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, {required bool compact}) {
    final collapsed = compact || _sidebarCollapsed;
    const muted = Color(0xffa0b7b0);
    const mint = Color(0xffa7decf);
    final emblem = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: mint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.apartment_rounded, color: Color(0xff153c35)),
    );

    return SizedBox(
      width: collapsed ? 64 : 232,
      child: Material(
        color: const Color(0xff142f2b),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  collapsed ? 8 : 14,
                  16,
                  collapsed ? 8 : 14,
                  8,
                ),
                children: [
                  if (collapsed)
                    Center(
                      child: compact
                          ? emblem
                          : IconButton(
                              tooltip: context.tr('expandSidebar'),
                              onPressed: () =>
                                  setState(() => _sidebarCollapsed = false),
                              icon: emblem,
                            ),
                    )
                  else
                    Row(
                      children: [
                        emblem,
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'BMS ET',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: context.tr('collapseSidebar'),
                          onPressed: () =>
                              setState(() => _sidebarCollapsed = true),
                          icon: const Icon(
                            Icons.keyboard_double_arrow_left_rounded,
                            color: muted,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 26),
                  for (final item in NavItem.all)
                    Padding(
                      padding: EdgeInsets.only(top: item.index == 3 ? 16 : 0),
                      child: _buildNavItem(context, item, collapsed: collapsed),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                collapsed ? 8 : 14,
                4,
                collapsed ? 8 : 14,
                12,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xff1e3d36),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xff35554c)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Tooltip(
                    message: context.tr('savedOnDevice'),
                    child: Row(
                      mainAxisAlignment: collapsed
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          color: mint,
                          size: 17,
                        ),
                        if (!collapsed) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              context.tr('offlineMode'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: mint, fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    NavItem item, {
    required bool collapsed,
  }) {
    final selected = _tab == item.index;
    final label = _navLabel(context, item);
    final color = selected ? const Color(0xffd6f6ea) : const Color(0xffb7cbc5);

    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: collapsed ? label : null,
        selected: selected,
        button: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: selected ? const Color(0xff285449) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: Colors.white.withValues(alpha: 0.08),
              focusColor: Colors.white.withValues(alpha: 0.14),
              onTap: () => setState(() => _tab = item.index),
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: collapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    if (!collapsed) const SizedBox(width: 12),
                    Icon(item.icon, size: 19, color: color),
                    if (!collapsed) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 14,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar() {
    return BlocBuilder<RoomBloc, RoomState>(
      buildWhen: (_, curr) => curr is RoomLoaded,
      builder: (context, state) {
        final alerts = state is RoomLoaded
            ? buildRoomAlerts(
                state.rooms,
                locale: context.appLocale.languageCode,
              )
            : const <RoomAlert>[];
        final searchLabel = context.tr('searchOffices');
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 640;
            return Container(
              height: 64,
              padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: AppColors.borderColor),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _navLabel(context, NavItem.all[_tab]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (wide)
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _tab = 1),
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: Text(searchLabel),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.lightSurface,
                        foregroundColor: AppColors.textDark,
                        side: const BorderSide(color: AppColors.borderColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: searchLabel,
                      onPressed: () => setState(() => _tab = 1),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  IconButton(
                    tooltip: context.tr('agreementAndOverdue'),
                    onPressed: () => _showNotificationsDialog(context, alerts),
                    icon: Badge(
                      isLabelVisible: alerts.isNotEmpty,
                      label: Text('${alerts.length}'),
                      child: Icon(
                        alerts.isEmpty
                            ? Icons.notifications_none_rounded
                            : Icons.notifications_active_rounded,
                        color: alerts.isEmpty ? null : const Color(0xffb91c1c),
                      ),
                    ),
                  ),
                  if (wide)
                    const SizedBox(
                      height: 24,
                      child: VerticalDivider(color: AppColors.borderColor),
                    ),
                  IconButton(
                    tooltip: context.tr('signOut'),
                    onPressed: () =>
                        context.read<AuthBloc>().add(AuthSignOut()),
                    icon: const Icon(Icons.logout_rounded),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTabContent() {
    switch (_tab) {
      case 0:
        return BlocBuilder<RoomBloc, RoomState>(
          buildWhen: (_, curr) => curr is RoomLoaded || curr is RoomLoading,
          builder: (context, state) {
            if (state is RoomLoaded) {
              return DashboardScreen(
                rooms: state.rooms,
                payments: state.payments,
                searchQuery: _search,
                onViewAllRooms: () => setState(() => _tab = 1),
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        );
      case 1:
        return BlocBuilder<RoomBloc, RoomState>(
          buildWhen: (_, curr) => curr is RoomLoaded || curr is RoomLoading,
          builder: (context, state) {
            if (state is RoomLoaded) {
              return RoomsScreen(
                rooms: state.rooms,
                payments: state.payments,
                paymentHistory: state.paymentHistory,
                searchQuery: _search,
                onSearchChanged: (v) {
                  _search = v;
                  context.read<RoomBloc>().add(RoomLoad(query: v));
                  setState(() {});
                },
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        );
      case 2:
        return const CustomersScreen();
      case 3:
        return const SettingsScreen();
      case 4:
        return const HelpScreen();
      default:
        return const SizedBox.shrink();
    }
  }
}
