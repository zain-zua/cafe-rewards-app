import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'glass_nav_bar.dart';

/// A role's frame: the current tab, with the floating glass nav on top.
/// Used by the customer and owner areas, each with its own [items].
/// go_router's [StatefulNavigationShell] keeps each tab's state.
class GlassShell extends StatelessWidget {
  const GlassShell({
    required this.navigationShell,
    required this.items,
    super.key,
  });

  final StatefulNavigationShell navigationShell;

  /// One per branch, in the same order as the router's branches.
  final List<GlassNavItem> items;

  /// Room each tab leaves at the bottom so the nav doesn't cover content.
  static const bottomPadding = GlassNavBar.height + 40;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          navigationShell,
          Positioned(
            left: 16,
            right: 16,
            bottom: 22,
            child: SafeArea(
              top: false,
              child: Center(
                // Stays a comfortable pill on tablets and the web.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: GlassNavBar(
                    items: items,
                    selectedIndex: navigationShell.currentIndex,
                    // Tapping the current tab again goes back to its top.
                    onSelected: (index) => navigationShell.goBranch(
                      index,
                      initialLocation: index == navigationShell.currentIndex,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
