import 'package:dualmate/schedule/ui/weeklyschedule/widgets/title_hyphenation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String split(String word) {
    final breaks = [0, ...syllableBreaks(word), word.length];
    return [
      for (var i = 0; i < breaks.length - 1; i++)
        word.substring(breaks[i], breaks[i + 1]),
    ].join('-');
  }

  // Every glyph of the test font is as wide as the font size.
  String fit(String title, double width, {double scale = 1}) => hyphenateTitle(
    title,
    style: const TextStyle(fontSize: 10),
    textScaler: TextScaler.linear(scale),
    maxWidth: width,
  ).replaceAll('\u200B', '|');

  test('breaks words where a syllable starts', () {
    expect(split('Datenbanken'), 'Da-ten-ban-ken');
    expect(split('Mathematik'), 'Ma-the-ma-tik');
    expect(split('Programmierung'), 'Pro-gram-mie-rung');
    expect(split('Rechnerarchitektur'), 'Rech-ne-rar-chi-tek-tur');
    expect(split('Management'), 'Ma-na-ge-ment');
    expect(split('Handlung'), 'Hand-lung');
  });

  test('keeps letters together that spell one sound', () {
    for (final word in ['Sprache', 'Wäsche', 'Sequenzen', 'Alphabet']) {
      final parts = split(word).split('-');
      for (final sound in ['ch', 'sch', 'qu', 'ph']) {
        if (!word.contains(sound)) continue;
        expect(parts.any((part) => part.contains(sound)), isTrue, reason: word);
      }
    }
  });

  test('leaves titles alone that fit', () {
    expect(fit('Datenbanken', 200), 'Datenbanken');
    expect(fit('IT Recht', 50), 'IT Recht');
  });

  test('hyphenates only the word that is too wide', () {
    expect(fit('Neue Datenbanken', 70), 'Neue Daten-|banken');
    expect(fit('Neue Datenbanken', 80, scale: 2), 'Neue Da-|ten-|ban-|ken');
  });

  test('gives up where not even one syllable fits', () {
    expect(fit('Datenbanken', 15), 'Datenbanken');
  });
}
