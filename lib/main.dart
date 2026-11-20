import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'logic/ml.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    runApp(SetupNeededApp(error: e));
    return;
  }

  // Start loading the fertilizer & irrigation models in the background.
  Models.load().ignore();

  final prefs = await SharedPreferences.getInstance();
  // "Remember me" unchecked → start signed out next launch.
  if (!(prefs.getBool('remember') ?? true) && FirebaseAuth.instance.currentUser != null) {
    await FirebaseAuth.instance.signOut();
  }

  runApp(ChangeNotifierProvider(create: (_) => AppState(prefs), child: const BaidarApp()));
}
