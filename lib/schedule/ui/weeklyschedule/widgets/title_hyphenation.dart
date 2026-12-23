import 'dart:collection';

import 'package:flutter/material.dart';

const String _breakableHyphen = '-\u200B';
const int _minWordLength = 6;
const int _minBefore = 2;
const int _minAfter = 3;
const int _maxCachedTitles = 256;

final _words = RegExp(r'\p{L}+', unicode: true);
final _vowel = RegExp('[aeiouyäöüàáâéèêíìîóòôúùû]', caseSensitive: false);
final _consonantUnit = RegExp('sch|ch|ck|ph|th|sh|qu|.', caseSensitive: false);
final _onset = RegExp(r'^([bcdfgkptv]r|[bfgkp]l)$', caseSensitive: false);

typedef _CacheKey = (String, double, double?, FontWeight?, TextScaler);
final _cache = LinkedHashMap<_CacheKey, String>();

/// Hyphenates only the words of [title] that are wider than [maxWidth].
///
/// The week grid is narrower than many German course names, and Flutter then
/// breaks a word after any letter without a hyphen.
String hyphenateTitle(
  String title, {
  required TextStyle style,
  required TextScaler textScaler,
  required double maxWidth,
}) {
  final key = (title, maxWidth, style.fontSize, style.fontWeight, textScaler);
  final cached = _cache.remove(key);
  if (cached != null) return _cache[key] = cached;

  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  );
  bool fits(String text) {
    painter
      ..text = TextSpan(text: text, style: style)
      ..layout();
    return painter.width <= maxWidth;
  }

  final result = title.replaceAllMapped(_words, (match) {
    final word = match[0]!;
    if (word.length < _minWordLength || fits(word)) return word;
    return _breakWord(word, fits);
  });
  painter.dispose();

  if (_cache.length >= _maxCachedTitles) _cache.remove(_cache.keys.first);
  return _cache[key] = result;
}

/// Fills each line with as many syllables as fit.
String _breakWord(String word, bool Function(String text) fits) {
  final breaks = syllableBreaks(word);
  final result = StringBuffer();
  var lineStart = 0;
  while (!fits(word.substring(lineStart))) {
    final end = breaks.lastWhere(
      (position) =>
          position > lineStart &&
          fits('${word.substring(lineStart, position)}-'),
      orElse: () => -1,
    );
    if (end < 0) break;
    result
      ..write(word.substring(lineStart, end))
      ..write(_breakableHyphen);
    lineStart = end;
  }
  result.write(word.substring(lineStart));
  return result.toString();
}

/// Positions in [word] where a German or English syllable plausibly starts.
///
/// The last consonant between two vowels opens the next syllable. Letters that
/// spell one sound stay together, and so do onsets such as the "gr" in
/// "Pro-gramm".
@visibleForTesting
List<int> syllableBreaks(String word) {
  final breaks = <int>[];
  var clusterStart = -1;
  var seenVowel = false;
  for (var i = 0; i < word.length; i++) {
    // The u in "qu" belongs to the consonant.
    final isVowel =
        _vowel.hasMatch(word[i]) &&
        !(i > 0 &&
            word[i].toLowerCase() == 'u' &&
            word[i - 1].toLowerCase() == 'q');
    if (!isVowel) {
      if (clusterStart < 0) clusterStart = i;
      continue;
    }
    if (seenVowel && clusterStart >= 0) {
      final cluster = word.substring(clusterStart, i);
      final units = _consonantUnit.allMatches(cluster).toList();
      final position =
          clusterStart + (_onsetStart(cluster, units) ?? units.last.start);
      if (position >= _minBefore && word.length - position >= _minAfter) {
        breaks.add(position);
      }
    }
    seenVowel = true;
    clusterStart = -1;
  }
  return breaks;
}

int? _onsetStart(String cluster, List<RegExpMatch> units) {
  if (units.length < 2) return null;
  final start = units[units.length - 2].start;
  final onset = cluster.substring(start);
  if (!_onset.hasMatch(onset)) return null;
  // "Hand-lung", but "Pro-blem": an l only joins right after the vowel.
  return onset.toLowerCase().endsWith('l') && start > 0 ? null : start;
}
