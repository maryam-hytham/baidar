import 'package:flutter_tts/flutter_tts.dart';

/// Reads today's advice aloud (for farmers who prefer listening to reading).
class Speech {
  Speech._();
  static final _tts = FlutterTts();

  /// Speaks [text] in Arabic or English; returns false if the phone has no voice for it.
  static Future<bool> say(String text, {required bool ar}) async {
    try {
      await _tts.stop();
      final lang = ar ? 'ar' : 'en-US';
      final ok = await _tts.isLanguageAvailable(lang);
      if (ok == false) return false;
      await _tts.setLanguage(lang);
      await _tts.setSpeechRate(0.45);
      await _tts.speak(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
