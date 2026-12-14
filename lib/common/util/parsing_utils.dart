import 'package:html/parser.dart' show parseFragment;

String trimAndEscapeString(String htmlString) {
  return parseFragment(htmlString).text?.trim() ?? '';
}

/// Runs [parse], keeping a [ParseException] as thrown and wrapping any other
/// failure with its stack.
T parseOrThrow<T>(T Function() parse) {
  try {
    return parse();
  } on ParseException {
    rethrow;
  } catch (e, trace) {
    throw ParseException.withInner(e, trace);
  }
}

class ParseException implements Exception {
  final Object innerException;
  final StackTrace trace;

  ParseException.withInner(this.innerException, this.trace);

  @override
  String toString() {
    return "Parse exception: $innerException \n$trace";
  }
}

class ElementNotFoundParseException extends ParseException {
  final String elementDescription;

  ElementNotFoundParseException(this.elementDescription)
    : super.withInner("Did not find: $elementDescription", StackTrace.current);

  @override
  String toString() {
    return "Did not find: $elementDescription";
  }
}
