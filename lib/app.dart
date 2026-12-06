import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'l10n/strings.dart';
import 'screens/auth_screens.dart';
import 'screens/onboarding_screen.dart';
import 'screens/shell.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/common.dart';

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
      home: !app.onboarded
          ? const OnboardingScreen()
          : StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Scaffold(body: Center(child: LogoFull(height: 180)));
                }
                // Key by uid so per-user state (tab navigators, streams) resets on account switch.
                return snap.data == null ? const LoginScreen() : HomeShell(key: ValueKey(snap.data!.uid));
              },
            ),
    );
  }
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
