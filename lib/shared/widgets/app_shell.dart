import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../core/constants/app_strings.dart';
import '../../core/responsive/layout_size.dart';
import '../../core/responsive/responsive_builder.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  static void openVerification(BuildContext context) =>
      _open(context, AppDestination.verification);

  static void openImport(BuildContext context) =>
      _open(context, AppDestination.importReport);

  static void _open(BuildContext context, AppDestination destination) {
    final index = AppRouter.destinations.indexWhere(
      (item) => item.destination == destination,
    );
    context.findAncestorStateOfType<_AppShellState>()?._select(index);
  }

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) {
      return;
    }
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final destinations = AppRouter.destinations;
    final current = destinations[_index];

    return ResponsiveBuilder(
      builder: (context, size) {
        final body = KeyedSubtree(
          key: ValueKey(current.destination),
          child: current.builder(context),
        );

        switch (size) {
          case LayoutSize.phone:
            return Scaffold(
              appBar: AppBar(title: Text(current.label)),
              drawer: NavigationDrawer(
                selectedIndex: _index,
                onDestinationSelected: (value) {
                  Navigator.of(context).pop();
                  _select(value);
                },
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(28, 16, 16, 16),
                    child: Text(AppStrings.appName),
                  ),
                  ...destinations.map(
                    (item) => NavigationDrawerDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  ),
                ],
              ),
              body: body,
            );
          case LayoutSize.tablet:
          case LayoutSize.desktop:
            return Scaffold(
              body: Row(
                children: [
                  NavigationRail(
                    extended: size == LayoutSize.desktop,
                    selectedIndex: _index,
                    onDestinationSelected: _select,
                    labelType: size == LayoutSize.desktop
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: size == LayoutSize.desktop
                          ? const Text(AppStrings.appName)
                          : Icon(
                              Icons.auto_graph,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                    ),
                    destinations: [
                      for (final item in destinations)
                        NavigationRailDestination(
                          icon: Icon(item.icon),
                          selectedIcon: Icon(item.selectedIcon),
                          label: Text(item.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(
                    child: Column(
                      children: [
                        AppBar(
                          automaticallyImplyLeading: false,
                          title: Text(current.label),
                        ),
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ],
              ),
            );
        }
      },
    );
  }
}
