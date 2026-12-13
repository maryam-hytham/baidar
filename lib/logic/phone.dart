/// Phone numbers and the text of urgent SMS messages. Pure Dart, so it is easy to test.

final _e164 = RegExp(r'^\+[1-9]\d{7,14}$');

/// True for a phone number in international format, e.g. +96891234567.
bool isE164(String s) => _e164.hasMatch(s);

/// Turns what a farmer types into +CCNNNNNNNN, or null if it is not a plausible number.
/// An Omani number can be typed as 8 digits (91234567), with 968, with 00968 or with +968.
/// Numbers from other countries must start with + or 00 and the country code.
String? normalizePhone(String input) {
  var s = input.trim().replaceAll(RegExp(r'[\s\-().]'), '');
  if (s.isEmpty) return null;
  if (s.startsWith('00')) s = '+${s.substring(2)}';
  if (!s.startsWith('+')) {
    if (s.startsWith('968') && s.length == 11) {
      s = '+$s';
    } else {
      if (s.startsWith('0')) s = s.substring(1);
      s = '+968$s';
    }
  }
  return isE164(s) ? s : null;
}

String _short(String name) => name.length <= 30 ? name : '${name.substring(0, 29)}…';

/// Text of an urgent alert. [soil] = critical soil health, otherwise watering is urgent.
/// Kept short: one SMS segment holds 160 Latin or 70 Arabic characters.
String urgentSmsText(String lang, String fieldName, {required bool soil}) {
  final n = _short(fieldName);
  if (lang == 'ar') {
    return soil
        ? 'بيدار عاجل: صحة تربة حقل $n حرجة. افتح التطبيق للتفاصيل.'
        : 'بيدار عاجل: حقل $n يحتاج إلى الري اليوم. افتح التطبيق للتفاصيل.';
  }
  return soil
      ? 'Baidar URGENT: soil health in $n is critical. Open the app for details.'
      : 'Baidar URGENT: $n needs watering today. Open the app for details.';
}

String testSmsText(String lang) => lang == 'ar'
    ? 'بيدار: هذه رسالة تجريبية. التنبيهات العاجلة ستصل إلى هذا الرقم.'
    : 'Baidar: this is a test message. Urgent alerts will reach this number.';
