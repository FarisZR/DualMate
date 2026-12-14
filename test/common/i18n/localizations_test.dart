import 'package:dualmate/common/i18n/localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final english = L(const Locale('en'));
  final german = L(const Locale('de'));

  List<String> calendarSyncLabels(L l) => <String>[
    l.calendarSyncPageTitle,
    l.calendarSyncPageSubtitle,
    l.calendarSyncPageEndSync,
    l.calendarSyncPageBeginSync,
  ];

  test('calendar sync labels are translated and not blank', () {
    for (final l in <L>[english, german]) {
      expect(calendarSyncLabels(l), everyElement(isNot(matches(r'^\s*$'))));
    }
    expect(german.calendarSyncPageTitle, isNot(english.calendarSyncPageTitle));
  });

  test('German locales with a region or full tag use German', () {
    // DatesRenderData builds L(Locale(localeName)) from strings like de_DE.
    for (final locale in const <Locale>[Locale('de', 'AT'), Locale('de_DE')]) {
      expect(L(locale).loading, german.loading);
    }
    expect(german.loading, isNot(english.loading));
  });

  test('unsupported locales fall back to English', () {
    final french = L(const Locale('fr'));
    expect(french.loading, english.loading);
    expect(calendarSyncLabels(french), calendarSyncLabels(english));
  });

  test('placeholders are kept for callers to replace', () {
    for (final l in <L>[english, german]) {
      expect(l.timetableSelectedCount, contains('{selected}'));
      expect(l.timetableSelectedCount, contains('{total}'));
    }
  });

  test('delegate supports exactly English and German', () {
    const delegate = LocalizationDelegate();
    expect(delegate.isSupported(const Locale('en')), isTrue);
    expect(delegate.isSupported(const Locale('de')), isTrue);
    expect(delegate.isSupported(const Locale('fr')), isFalse);
  });
}
