import 'package:dualmate/dualis/service/dualis_website_model.dart';
import 'package:dualmate/dualis/service/parsing/all_modules_extract.dart';
import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:dualmate/dualis/service/parsing/urls_from_main_page_extract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a missing element surfaces as itself with readable diagnostics', () {
    expect(
      () => UrlsFromMainPageExtract().parseMainPage(
        '<html></html>',
        DualisUrls(),
        dualisEndpoint,
      ),
      throwsA(
        isA<ElementNotFoundParseException>()
            .having((e) => e.elementDescription, 'element', 'link000307')
            .having(
              (e) => '${e.innerException}',
              'inner',
              contains('link000307'),
            )
            .having((e) => e.trace, 'trace', isA<StackTrace>())
            .having((e) => '$e', 'message', 'Did not find: link000307'),
      ),
    );
  });

  test('an unexpected failure is wrapped with its cause and stack', () {
    const html =
        '<table><tbody><tr>'
        '<td class="tbdata"></td><td class="tbdata"></td>'
        '<td class="tbdata"></td><td class="tbdata"></td>'
        '<td class="tbdata"></td><td class="tbdata"></td>'
        '</tr></tbody></table>';

    expect(
      () => AllModulesExtract().extractAllModules(html),
      throwsA(
        isA<ParseException>()
            .having(
              (e) => e,
              'type',
              isNot(isA<ElementNotFoundParseException>()),
            )
            .having((e) => e.innerException, 'inner', isA<RangeError>())
            .having((e) => '${e.trace}', 'trace', isNotEmpty),
      ),
    );
  });
}
