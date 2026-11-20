import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'dashboard_screen.dart';
import 'devices_screen.dart';
import 'fields_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'menu_screen.dart';

/// One navigator per tab so detail pages keep the bottom bar (as in the wireframes).
final tabNavKeys = List.generate(5, (_) => GlobalKey<NavigatorState>());

void openMenu(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const MenuScreen()));

/// Jump to Home showing [fieldId].
void showFieldOnHome(BuildContext context, String fieldId) {
  final app = context.read<AppState>();
  app.selectField(fieldId);
  tabNavKeys[0].currentState?.popUntil((r) => r.isFirst);
  app.setTab(0);
}

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _pages = [HomeScreen(), DashboardScreen(), FieldsScreen(), DevicesScreen(), HistoryScreen()];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = tabNavKeys[app.tab].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (app.tab != 0) {
          app.setTab(0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: app.tab,
          children: [
            for (var i = 0; i < _pages.length; i++)
              Navigator(
                key: tabNavKeys[i],
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _pages[i]),
              ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: app.tab,
          onDestinationSelected: (i) {
            if (i == app.tab) {
              tabNavKeys[i].currentState?.popUntil((r) => r.isFirst);
            } else {
              app.setTab(i);
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: context.tr('nav_home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: context.tr('nav_dash'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.landscape_outlined),
              selectedIcon: const Icon(Icons.landscape),
              label: context.tr('nav_fields'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.sensors_outlined),
              selectedIcon: const Icon(Icons.sensors),
              label: context.tr('nav_devices'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.history),
              selectedIcon: const Icon(Icons.history),
              label: context.tr('nav_history'),
            ),
          ],
        ),
      ),
    );
  }
}
