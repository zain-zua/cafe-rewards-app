import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/glass_nav_bar.dart';
import '../../core/widgets/glass_shell.dart';

/// The owner's tabs: Today, Menu, Offers, Till, Profile.
/// No customer list: the owner sees totals only, for customers' privacy.
class OwnerShell extends StatelessWidget {
  const OwnerShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const items = [
    GlassNavItem(
      label: 'Today',
      icon: Icons.insights_outlined,
      selectedIcon: Icons.insights,
    ),
    GlassNavItem(
      label: 'Menu',
      icon: Icons.restaurant_menu_outlined,
      selectedIcon: Icons.restaurant_menu,
    ),
    GlassNavItem(
      label: 'Offers',
      icon: Icons.local_offer_outlined,
      selectedIcon: Icons.local_offer,
    ),
    GlassNavItem(
      label: 'Till',
      icon: Icons.qr_code_scanner_outlined,
      selectedIcon: Icons.qr_code_scanner,
    ),
    GlassNavItem(
      label: 'Profile',
      icon: Icons.person_outline,
      selectedIcon: Icons.person,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      GlassShell(navigationShell: navigationShell, items: items);
}
