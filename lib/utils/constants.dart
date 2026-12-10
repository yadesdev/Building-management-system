import 'package:flutter/material.dart';

/// App theme colors
class AppColors {
  static const Color primary = Color(0xff176b5b);
  static const Color darkSurface = Color(0xff103a33);
  static const Color lightSurface = Color(0xfff5f7f6);
  static const Color accentLight = Color(0xffa7decf);
  static const Color textDark = Color(0xff153c35);
  static const Color textMuted = Color(0xff548675);
  static const Color borderColor = Color(0xffe7ece9);
  static const Color successColor = Color(0xff287354);
  static const Color errorColor = Colors.red;
}

/// App constants
class AppConstants {
  static const String appTitle = 'BMS ET | Building Manager';
  static const String databaseName = 'building_manager.sqlite';
  static const int minPasswordLength = 6;
}

/// Sidebar navigation items
class NavItem {
  final String label;
  final IconData icon;
  final int index;

  const NavItem({required this.label, required this.icon, required this.index});

  static List<NavItem> get all => const [
    NavItem(label: 'Dashboard', icon: Icons.dashboard_rounded, index: 0),
    NavItem(label: 'Offices', icon: Icons.meeting_room_rounded, index: 1),
    NavItem(label: 'Customers', icon: Icons.people_outline_rounded, index: 2),
    NavItem(label: 'Settings', icon: Icons.settings_rounded, index: 3),
    NavItem(label: 'Help', icon: Icons.help_center_rounded, index: 4),
  ];

  static List<String> get labels => all.map((n) => n.label).toList();
}

/// Screen titles for each tab index
class ScreenTitles {
  static const List<String> all = [
    'Dashboard',
    'Offices',
    'Customers',
    'Settings',
    'Help',
  ];
}
