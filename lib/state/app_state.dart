import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide UI state: language, onboarding, selected field and current tab.
class AppState extends ChangeNotifier {
  AppState(this._prefs) : locale = _prefs.getString('locale') ?? 'en', selectedFieldId = _prefs.getString('field');

  final SharedPreferences _prefs;
  String locale;
  String? selectedFieldId;
  int tab = 0;

  /// 'farmer' or 'admin' while a demo account is open (kept in memory only).
  String? demoRole;

  void setDemo(String? role) {
    demoRole = role;
    notifyListeners();
  }

  bool get isAr => locale == 'ar';

  void setLocale(String l) {
    locale = l;
    _prefs.setString('locale', l);
    notifyListeners();
  }

  void toggleLocale() => setLocale(isAr ? 'en' : 'ar');

  /// "What the app does" is shown once per account on each device.
  bool onboardedFor(String uid) => _prefs.getBool('onboarded_$uid') ?? false;

  void finishOnboarding(String uid) {
    _prefs.setBool('onboarded_$uid', true);
    notifyListeners();
  }

  void selectField(String? id) {
    selectedFieldId = id;
    if (id == null) {
      _prefs.remove('field');
    } else {
      _prefs.setString('field', id);
    }
    notifyListeners();
  }

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  bool get rememberMe => _prefs.getBool('remember') ?? true;
  set rememberMe(bool v) => _prefs.setBool('remember', v);
}
