import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:html/dom.dart';

Element getElementByTagName(
  Document document,
  String localName, [
  int index = 0,
]) {
  var list = document.getElementsByTagName(localName);

  if (index >= list.length) throw ElementNotFoundParseException(localName);

  return list[index];
}

Element getElementByClassName(
  Document document,
  String className, [
  int index = 0,
]) {
  var list = document.getElementsByClassName(className);

  if (index >= list.length) throw ElementNotFoundParseException(className);

  return list[index];
}

Element getElementById(Document document, String id) {
  var element = document.getElementById(id);

  if (element == null) throw ElementNotFoundParseException(id);

  return element;
}
