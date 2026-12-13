import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseOrThrow returns the parsed value', () {
    expect(parseOrThrow(() => 42), 42);
  });

  test('parseOrThrow keeps a ParseException as thrown', () {
    final original = ElementNotFoundParseException('table');

    expect(
      () => parseOrThrow<void>(() => throw original),
      throwsA(same(original)),
    );
  });

  test('parseOrThrow wraps any other failure with its cause and stack', () {
    expect(
      () => parseOrThrow<void>(() => <int>[][0]),
      throwsA(
        isA<ParseException>()
            .having((e) => e.innerException, 'inner', isA<RangeError>())
            .having((e) => '${e.trace}', 'trace', isNotEmpty),
      ),
    );
  });

  test('trimAndEscapeString decodes entities and trims', () {
    expect(trimAndEscapeString('  a &amp; <b>b</b> '), 'a & b');
  });
}
