import 'package:baidar/logic/phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizePhone', () {
    test('an Omani number typed in different ways', () {
      for (final s in ['91234567', '+968 9123 4567', '00968 9123-4567', '96891234567', '(968) 91234567']) {
        expect(normalizePhone(s), '+96891234567', reason: s);
      }
    });

    test('numbers from other countries need the country code', () {
      expect(normalizePhone('+1 415 555 2671'), '+14155552671');
      expect(normalizePhone('0044 20 7946 0958'), '+442079460958');
    });

    test('things that are not phone numbers', () {
      for (final s in ['', '  ', 'abc', '12', '+0123456789', '9123456789012345678']) {
        expect(normalizePhone(s), isNull, reason: s);
      }
    });

    test('isE164', () {
      expect(isE164('+96891234567'), isTrue);
      expect(isE164('96891234567'), isFalse);
      expect(isE164('+968'), isFalse);
    });
  });

  group('SMS text', () {
    test('English urgent messages fit one SMS and name the field', () {
      final w = urgentSmsText('en', 'North field', soil: false);
      final s = urgentSmsText('en', 'North field', soil: true);
      expect(w, contains('North field'));
      expect(w, contains('watering'));
      expect(s, contains('soil health'));
      expect(w.length, lessThanOrEqualTo(160));
      expect(s.length, lessThanOrEqualTo(160));
    });

    test('Arabic messages name the field and long names are shortened', () {
      expect(urgentSmsText('ar', 'حقلي', soil: false), contains('حقلي'));
      expect(urgentSmsText('en', 'x' * 100, soil: false).length, lessThan(120));
    });

    test('a test message exists in both languages', () {
      expect(testSmsText('en'), isNotEmpty);
      expect(testSmsText('ar'), isNotEmpty);
    });
  });
}
