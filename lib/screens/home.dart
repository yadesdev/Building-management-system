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
import 'auth/gate.dart';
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
        return context.tr('settings');
      case 3:
        return context.tr('help');
      default:
        return item.label;
    }
  }

  void _showNotificationsDialog(BuildContext context, List<RoomAlert> alerts) {
    final roomBloc = context.read<RoomBloc>();
    showRightSideSheet<void>(
      context: context,
      width: 520,
      builder: (sheetCtx) => RightSideSheetLayout(
        title: 'Building Alerts (${alerts.length})',
        subtitle: 'Rental agreement expirations and overdue rent payments.',
        icon: Icons.notifications_active_rounded,
        body: alerts.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'No expired agreements or overdue rent payments right now.',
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
                              showRightSideSheet<void>(
                                context: context,
                                width: 780,
                                builder: (_) => BlocProvider.value(
                                  value: roomBloc,
                                  child: RoomDetailDialog(
                                    roomId: alert.room.id!,
                                    initialRoom: alert.room,
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Inspect'),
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
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: AppColors.errorColor,
              ),
            );
          } else if (state is RoomAdded) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(context.tr('officeAdded'))));
          } else if (state is RoomCleared) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('officesCleared'))),
            );
          }
        },
        child: Scaffold(
          body: Row(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final forceCollapsed = constraints.maxWidth < 720;
                  final collapsed = forceCollapsed || _sidebarCollapsed;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: collapsed ? 72 : 224,
                    color: const Color(0xff173e35),
                    padding: EdgeInsets.fromLTRB(
                      collapsed ? 10 : 16,
                      18,
                      collapsed ? 10 : 16,
                      12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 42,
                          child: collapsed
                              ? Center(
                                  child: IconButton(
                                    tooltip: 'Expand sidebar',
                                    onPressed: () => setState(
                                      () => _sidebarCollapsed = false,
                                    ),
                                    icon: const Icon(
                                      Icons.menu_rounded,
                                      color: Color(0xffd8eee7),
                                    ),
                                  ),
                                )
                              : Row(
                                  children: [
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.apartment_rounded,
                                      color: Color(0xffb8dfd2),
                                      size: 28,
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'HAVEN',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          letterSpacing: 3,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Collapse sidebar',
                                      onPressed: () => setState(
                                        () => _sidebarCollapsed = true,
                                      ),
                                      icon: const Icon(
                                        Icons
                                            .keyboard_double_arrow_left_rounded,
                                        color: Color(0xffa8beb7),
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 24),
                        if (!collapsed)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              context.tr('workspace'),
                              style: TextStyle(
                                color: Color(0xff91aca4),
                                fontSize: 10,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (!collapsed) const SizedBox(height: 8),
                        for (final item in NavItem.all)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Tooltip(
                              message: item.label,
                              child: Material(
                                color: _tab == item.index
                                    ? const Color(0xff315b51)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(7),
                                  onTap: () =>
                                      setState(() => _tab = item.index),
                                  child: SizedBox(
                                    height: 46,
                                    child: Row(
                                      mainAxisAlignment: collapsed
                                          ? MainAxisAlignment.center
                                          : MainAxisAlignment.start,
                                      children: [
                                        if (!collapsed)
                                          const SizedBox(width: 10),
                                        Icon(
                                          item.icon,
                                          size: 20,
                                          color: _tab == item.index
                                              ? const Color(0xffd8eee7)
                                              : const Color(0xffa8beb7),
                                        ),
                                        if (!collapsed) ...[
                                          const SizedBox(width: 12),
                                          Text(
                                            _navLabel(context, item),
                                            style: TextStyle(
                                              color: _tab == item.index
                                                  ? Colors.white
                                                  : const Color(0xffb2c3be),
                                              fontSize: 14,
                                              fontWeight: _tab == item.index
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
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
                        const Spacer(),
                        if (!collapsed)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xff20483f),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xff315d53),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cloud_off_outlined,
                                  color: Color(0xffb8dfd2),
                                  size: 18,
                                ),
                                SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        context.tr('localWorkspace'),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        context.tr('savedOnDevice'),
                                        style: TextStyle(
                                          color: Color(0xffadc2bc),
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              Expanded(
                child: Column(
                  children: [
                    BlocBuilder<RoomBloc, RoomState>(
                      buildWhen: (_, curr) => curr is RoomLoaded,
                      builder: (context, state) {
                        final alerts = state is RoomLoaded
                            ? buildRoomAlerts(
                                state.rooms,
                                locale: context.l10n.locale.languageCode,
                              )
                            : const <RoomAlert>[];
                        return LayoutBuilder(
                          builder: (context, headerConstraints) {
                            final compact = headerConstraints.maxWidth < 720;
                            return Container(
                              height: 75,
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 20 : 32,
                              ),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                border: Border(
                                  bottom: BorderSide(
                                    color: AppColors.borderColor,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    ScreenTitles.all[_tab],
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xff173d36),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (!compact) ...[
                                    const Icon(
                                      Icons.cloud_off_outlined,
                                      color: Color(0xff548675),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      context.tr('offlineMode'),
                                      style: TextStyle(
                                        color: Color(0xff548675),
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                  ],
                                  IconButton(
                                    tooltip: 'Agreement & payment alerts',
                                    onPressed: () => _showNotificationsDialog(
                                      context,
                                      alerts,
                                    ),
                                    icon: Badge(
                                      isLabelVisible: alerts.isNotEmpty,
                                      label: Text('${alerts.length}'),
                                      child: Icon(
                                        alerts.isEmpty
                                            ? Icons.notifications_none_rounded
                                            : Icons
                                                  .notifications_active_rounded,
                                        color: alerts.isEmpty
                                            ? null
                                            : const Color(0xffb91c1c),
                                      ),
                                    ),
                                  ),
                                  if (!compact) const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: context.tr('searchOffices'),
                                    icon: const Icon(Icons.search_rounded),
                                    onPressed: () => setState(() => _tab = 1),
                                  ),
                                  if (!compact) const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Sign out',
                                    onPressed: () {
                                      context.read<AuthBloc>().add(
                                        AuthSignOut(),
                                      );
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute(
                                          builder: (_) => const Gate(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.logout_rounded),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                    Expanded(child: _buildTabContent()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
        return const SettingsScreen();
      case 3:
        return const HelpScreen();
      default:
        return const SizedBox.shrink();
    }
  }
}
