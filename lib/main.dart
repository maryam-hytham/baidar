import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'logic/ml.dart';
import 'platform/boot_stage.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  bootStage('firebase');
  try {
    await firebaseSdkReady();
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
          .timeout(const Duration(seconds: 45));
    }
  } catch (e) {
    runApp(SetupNeededApp(error: e, onRetry: main));
    return;
  }

  bootStage('settings');
  final prefs = await SharedPreferences.getInstance();
  // "Remember me" unchecked → start signed out next launch.
  if (!(prefs.getBool('remember') ?? true) && FirebaseAuth.instance.currentUser != null) {
    await FirebaseAuth.instance.signOut();
  }

  bootStage('ui');
  runApp(ChangeNotifierProvider(create: (_) => AppState(prefs), child: const BaidarApp()));

  // Load the fertilizer & irrigation models once the first screen is up (they are large).
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future<void>.delayed(const Duration(milliseconds: 300), () => Models.load().ignore());
  });
}
