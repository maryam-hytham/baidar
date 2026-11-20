import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide UI state: language, onboarding, selected field and current tab.
class AppState extends ChangeNotifier {
  AppState(this._prefs)
    : locale = _prefs.getString('locale') ?? 'en',
      onboarded = _prefs.getBool('onboarded') ?? false,
      selectedFieldId = _prefs.getString('field');

  final SharedPreferences _prefs;
  String locale;
  bool onboarded;
  String? selectedFieldId;
  int tab = 0;

  bool get isAr => locale == 'ar';

  void setLocale(String l) {
    locale = l;
    _prefs.setString('locale', l);
    notifyListeners();
  }

  void toggleLocale() => setLocale(isAr ? 'en' : 'ar');

  void finishOnboarding() {
    onboarded = true;
    _prefs.setBool('onboarded', true);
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
