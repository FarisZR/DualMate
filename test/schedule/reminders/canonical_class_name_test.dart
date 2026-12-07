import 'package:dualmate/schedule/reminders/canonical_class_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CanonicalClassName', () {
    test(
      'normalizes online prefixes and suffixes independently of display',
      () {
        expect(CanonicalClassName.fromTitle('Online - Recht'), 'Recht');
        expect(CanonicalClassName.fromTitle('Recht online'), 'Recht');
        expect(CanonicalClassName.fromTitle('(ONLINE) - Recht'), 'Recht');
      },
    );

    test('removes recognized course-code prefixes', () {
      expect(
        CanonicalClassName.fromTitle('T3MB9025 Fluidmechanik'),
        'Fluidmechanik',
      );
      expect(CanonicalClassName.fromTitle('W3WI_SE411 Recht'), 'Recht');
      expect(CanonicalClassName.fromTitle('ABC12 - Seminar'), 'Seminar');
    });

    test('exposes and removes strict course-code prefixes', () {
      const title = 'WWIA23B2 - Recht';

      expect(CanonicalClassName.courseCodePrefix(title), 'WWIA23B2 -');
      expect(CanonicalClassName.removeCourseCodePrefix(title), 'Recht');
    });

    test('recognizes fallback uppercase course-code prefixes', () {
      const title = 'AB-12 Recht';

      expect(CanonicalClassName.courseCodePrefix(title), 'AB-12');
      expect(CanonicalClassName.fromTitle(title), 'Recht');
    });

    test('preserves meaningful title distinctions', () {
      expect(CanonicalClassName.fromTitle('Recht II'), 'Recht II');
      expect(CanonicalClassName.fromTitle('Recht'), isNot('Recht II'));
      expect(
        CanonicalClassName.fromTitle('Netztechnik Gruppe A'),
        'Netztechnik Gruppe A',
      );
      expect(CanonicalClassName.fromTitle('Windows 11'), 'Windows 11');
      expect(
        CanonicalClassName.fromTitle(
          'Klausur Rechnerarchitekturen B2 - A. Hochstatter (Klausuraufsicht) B6 - J. Hochstatter (Klausuraufsicht)',
        ),
        'Klausur Rechnerarchitekturen B2 - A. Hochstatter (Klausuraufsicht) B6 - J. Hochstatter (Klausuraufsicht)',
      );
    });

    test('identifies and strips trailing DHBW class-code suffixes without changing fromTitle', () {
      expect(
        CanonicalClassName.removeCourseCodeSuffix(
          'Klausur Netztechnik  KA-TINF25B6',
        ),
        'Klausur Netztechnik',
      );
      expect(
        CanonicalClassName.removeCourseCodeSuffix(
          'Klausur Geschäftsprozesse  KA-TINF25B2, KA-TINF25B1, KA-TINF25B4, KA-TINF25B5, KA-TINF25B6',
        ),
        'Klausur Geschäftsprozesse',
      );
      expect(
        CanonicalClassName.removeCourseCodeSuffix(
          'Klausur Webengineeering III  KA-TINF25B4, KA-TINF25B5',
        ),
        'Klausur Webengineeering III',
      );
      expect(
        CanonicalClassName.courseCodeSuffix('Klausur Netztechnik  KA-TINF25B6'),
        'KA-TINF25B6',
      );
      expect(CanonicalClassName.courseCodeSuffix('KA-TINF25B6'), isNull);
      expect(
        CanonicalClassName.fromTitle('Klausur Netztechnik  KA-TINF25B6'),
        'Klausur Netztechnik KA-TINF25B6',
      );
    });

    test(
      'normalizes whitespace but keeps exact case-sensitive wording stable',
      () {
        expect(CanonicalClassName.fromTitle('  Recht   II  '), 'Recht II');
        expect(
          CanonicalClassName.fromTitle('Wirtschaftsrecht'),
          isNot('Recht'),
        );
      },
    );
  });
}
