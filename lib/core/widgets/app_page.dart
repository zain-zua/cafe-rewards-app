import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import '../../providers/cafe_config_provider.dart';
import 'glass_shell.dart';

/// The layout every tab (customer and owner) shares: the café's name in small
/// capitals over a big title, then the tab's content, scrolling, with room
/// at the bottom for the floating nav.
class AppPage extends ConsumerWidget {
  const AppPage({
    required this.title,
    required this.children,
    this.trailing,
    super.key,
  });

  final String title;
  final List<Widget> children;

  /// Optional widget at the right of the title row.
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cafe = ref.watch(cafeConfigProvider);
    final colors = context.appColors;

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              20,
              28,
              20,
              GlassShell.bottomPadding,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cafe.displayName.toUpperCase(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.8,
                            color: colors.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 18),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
