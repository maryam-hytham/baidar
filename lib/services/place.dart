import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// The town and region of a field's location ("Sohar, Oman"), from BigDataCloud's free
/// key-less client lookup. Saved on the phone, so each place is looked up once per language.
class PlaceService {
  PlaceService._();

  static final _mem = <String, String?>{};

  static Future<String?> name(double lat, double lng, {required bool ar}) async {
    if (lat == 0 && lng == 0) return null;
    final key = 'place|${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}|${ar ? 'ar' : 'en'}';
    if (_mem.containsKey(key)) return _mem[key];
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(key);
      if (saved != null) return _mem[key] = saved;
    } catch (_) {}
    try {
      final uri = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
        'latitude': lat.toStringAsFixed(4),
        'longitude': lng.toStringAsFixed(4),
        'localityLanguage': ar ? 'ar' : 'en',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      // Short names: "Wilayat Sohar" → "Sohar", "محافظة شمال الباطنة" → "شمال الباطنة".
      String s(String k) => (j[k] as String? ?? '')
          .replaceAll(RegExp(r'^(ولاية|محافظة|مدينة|لواء|قضاء|منطقة|إمارة)\s+'), '')
          .replaceAll(RegExp(r'^(Wilayat|Governorate of|Province of)\s+', caseSensitive: false), '')
          .replaceAll(RegExp(r'\s+(Governorate|Province|Region|Wilayat)$', caseSensitive: false), '')
          .trim();
      final town = [s('locality'), s('city')].firstWhere((x) => x.isNotEmpty, orElse: () => '');
      final region = s('principalSubdivision');
      final country = s('countryName');
      final parts = <String>[
        if (town.isNotEmpty) town,
        if (region.isNotEmpty && (town.isEmpty || !region.contains(town))) region,
        if (country.isNotEmpty) country,
      ];
      if (parts.isEmpty) return null;
      final out = parts.take(2).join(ar ? '، ' : ', ');
      _mem[key] = out;
      await prefs?.setString(key, out);
      return out;
    } catch (_) {
      return null; // offline: the coordinates are shown instead
    }
  }
}
