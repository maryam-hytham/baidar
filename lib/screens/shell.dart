import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/alerts_hub.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'dashboard_screen.dart';
import 'fields_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'manual_check_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(create: (_) => AlertsHub(), child: const _Shell());
  }
}

class _Shell extends StatelessWidget {
  const _Shell();

  static const _pages = [HomeScreen(), DashboardScreen(), ManualCheckScreen(), FieldsScreen(), HistoryScreen()];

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
        bottomNavigationBar: _BottomBar(
          selected: app.tab,
          icons: const [
            (Icons.home_outlined, Icons.home),
            (Icons.insights_outlined, Icons.insights),
            (Icons.edit_note_outlined, Icons.edit_note),
            (Icons.landscape_outlined, Icons.landscape),
            (Icons.history, Icons.history),
          ],
          labels: [
            context.tr('nav_home'),
            context.tr('nav_dash'),
            context.tr('nav_manual'),
            context.tr('nav_fields'),
            context.tr('nav_history'),
          ],
          onTap: (i) {
            if (i == app.tab) {
              tabNavKeys[i].currentState?.popUntil((r) => r.isFirst);
            } else {
              app.setTab(i);
            }
          },
        ),
      ),
    );
  }
}

/// Tab bar from the final design (thin top line, active tab in brown), with an icon above each label.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.selected, required this.labels, required this.icons, required this.onTap});
  final int selected;
  final List<String> labels;
  final List<(IconData, IconData)> icons;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: C.bg,
    child: SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: C.line)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(i == selected ? icons[i].$2 : icons[i].$1, size: 26, color: i == selected ? C.brown : C.olive),
                        const SizedBox(height: 2),
                        Text(
                          labels[i],
                          textAlign: TextAlign.center,
                          style: headStyle(context.isAr, size: 18, color: i == selected ? C.brown : C.olive),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
