import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'l10n/strings.dart';
import 'screens/auth_screens.dart';
import 'screens/onboarding_screen.dart';
import 'screens/shell.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'screens/admin_screens.dart';
import 'screens/demo_screen.dart' show leaveAccount;
import 'services/db.dart';

const _locales = [Locale('en'), Locale('ar')];
const _delegates = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

class BaidarApp extends StatelessWidget {
  const BaidarApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MaterialApp(
      title: 'Baidar',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(app.isAr),
      locale: Locale(app.locale),
      supportedLocales: _locales,
      localizationsDelegates: _delegates,
      home: const _Entry(),
    );
  }
}

/// Entrance: animated logo, then sign in, then (once per account) "what the app does", then the app.
class _Entry extends StatefulWidget {
  const _Entry();
  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        final user = snap.data;
        final Widget page;
        if (!_splashDone || snap.connectionState == ConnectionState.waiting) {
          page = const SplashScreen(key: ValueKey('splash'));
        } else if (app.demoRole != null) {
          // A demo account opens the whole app (farmer) or the admin app, from memory.
          page = app.demoRole == 'admin'
              ? const AdminShell(key: ValueKey('demo-admin'))
              : const HomeShell(key: ValueKey('demo-farmer'));
        } else if (user == null) {
          page = const LoginScreen(key: ValueKey('login'));
        } else if (!app.onboardedFor(user.uid)) {
          page = OnboardingScreen(key: ValueKey('about_${user.uid}'));
        } else {
          // Key by uid so per-user state (tab navigators, streams) resets on account switch.
          page = _AccountGate(key: ValueKey(user.uid));
        }
        return AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: page);
      },
    );
  }
}

/// After sign-in: admins get the admin app, suspended accounts a notice, farmers their farm.
class _AccountGate extends StatefulWidget {
  const _AccountGate({super.key});
  @override
  State<_AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<_AccountGate> {
  final _account = Db.account();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _account,
    builder: (context, snap) {
      final a = snap.data;
      if (a == null) return const SplashScreen();
      if (a.disabled) return const _Suspended();
      return a.admin ? const AdminShell() : const HomeShell();
    },
  );
}

class _Suspended extends StatelessWidget {
  const _Suspended();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Logo(height: 40),
            const SizedBox(height: 32),
            EmptyState(
              icon: Icons.block_rounded,
              title: context.tr('mg_you_suspended'),
              body: context.tr('mg_you_suspended_sub'),
              action: OutlinedButton.icon(
                onPressed: () => leaveAccount(context),
                icon: const Icon(Icons.logout),
                label: Text(context.tr('log_out')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shown when Firebase could not start (no connection, or its code could not load).
class SetupNeededApp extends StatelessWidget {
  const SetupNeededApp({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(false),
    supportedLocales: _locales,
    localizationsDelegates: _delegates,
    home: Builder(
      builder: (context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Logo(height: 48),
                const SizedBox(height: 32),
                Text(context.tr('setup_title'), style: displayStyle(false, size: 28)),
                const SizedBox(height: 12),
                Text(context.tr('setup_body')),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(context.tr('try_again')),
                ),
                const SizedBox(height: 16),
                Text('$error', style: const TextStyle(color: C.muted, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
