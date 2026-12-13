import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/db.dart';
import '../services/demo_store.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import '../widgets/common.dart';

/// Opens the whole app as a demo account. Nothing is written to Firebase.
Future<void> openDemo(BuildContext context, String role) async {
  final app = context.read<AppState>();
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (d) => PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [const CircularProgressIndicator(), const SizedBox(height: 16), Text(d.tr('demo_opening'))],
            ),
          ),
        ),
      ),
    ),
  );
  final store = role == 'admin' ? await DemoStore.forAdmin(ar: app.isAr) : await DemoStore.forFarmer(ar: app.isAr);
  Db.demo = store;
  app
    ..selectField(store.fields.isEmpty ? null : store.fields.first.id)
    ..setTab(0)
    ..setDemo(role);
  nav.popUntil((r) => r.isFirst);
}

/// Leaves the demo, or signs out of a real account.
Future<void> leaveAccount(BuildContext context) async {
  final app = context.read<AppState>();
  final nav = Navigator.of(context, rootNavigator: true);
  app
    ..selectField(null)
    ..setTab(0);
  if (Db.demo != null) {
    Db.demo = null;
    app.setDemo(null);
  } else {
    await FirebaseAuth.instance.signOut();
  }
  nav.popUntil((r) => r.isFirst);
}

/// "Try Baidar": enter as a farmer or as the admin.
class DemoScreen extends StatelessWidget {
  const DemoScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        FadeSlideIn(child: DisplayTitle(context.tr('demo_title'))),
        const SizedBox(height: 6),
        Text(context.tr('demo_sub'), style: const TextStyle(color: C.muted, fontSize: 15)),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: _RoleCard(
            icon: Icons.agriculture,
            title: context.tr('demo_farmer'),
            body: context.tr('demo_farmer_sub'),
            points: [context.tr('demo_f1'), context.tr('demo_f2'), context.tr('demo_f3')],
            color: C.olive,
            soft: C.cropBg,
            onTap: () => openDemo(context, 'farmer'),
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 180),
          child: _RoleCard(
            icon: Icons.admin_panel_settings_outlined,
            title: context.tr('demo_admin'),
            body: context.tr('demo_admin_sub'),
            points: [context.tr('demo_a1'), context.tr('demo_a2'), context.tr('demo_a3')],
            color: C.brown,
            soft: C.soilBg,
            onTap: () => openDemo(context, 'admin'),
          ),
        ),
        const SizedBox(height: 18),
        InfoBanner(
          context.tr('demo_source', {'d': DemoStore.stationId, 'c': DemoStore.channelId}),
          tone: Tone.neutral,
          icon: Icons.sensors,
        ),
        const SizedBox(height: 24),
      ],
    ),
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.points,
    required this.color,
    required this.soft,
    required this.onTap,
  });
  final IconData icon;
  final String title, body;
  final List<String> points;
  final Color color, soft;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      elevation: 2,
      shadowColor: const Color(0x26475835),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(18)),
                    child: Icon(icon, color: color, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: headStyle(context.isAr, size: 24, color: color)),
                        Text(body, style: const TextStyle(color: C.muted, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final p in points)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 18, color: color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(p, style: const TextStyle(fontSize: 14))),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onTap,
                style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.login_rounded),
                label: Text(context.tr('demo_enter_as', {'r': title})),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
