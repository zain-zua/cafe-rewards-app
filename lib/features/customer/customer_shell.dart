import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/glass_nav_bar.dart';
import '../../core/widgets/glass_shell.dart';

/// The customer's tabs: Home, Menu, Rewards, Profile.
class CustomerShell extends StatelessWidget {
  const CustomerShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const items = [
    GlassNavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
    ),
    GlassNavItem(
      label: 'Menu',
      icon: Icons.local_cafe_outlined,
      selectedIcon: Icons.local_cafe,
    ),
    GlassNavItem(
      label: 'Rewards',
      icon: Icons.card_giftcard_outlined,
      selectedIcon: Icons.card_giftcard,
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
