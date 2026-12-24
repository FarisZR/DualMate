import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/refresh_failed_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget app({
    String? message,
    bool isRetrying = false,
    VoidCallback? onRetry,
    ({String label, VoidCallback onPressed})? action,
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) => MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('de')],
    home: MediaQuery.withClampedTextScaling(
      minScaleFactor: textScale,
      child: Scaffold(
        body: Column(
          children: [
            RefreshFailedBanner(
              message: message,
              isRetrying: isRetrying,
              onRetry: () async => onRetry?.call(),
              action: action,
            ),
          ],
        ),
      ),
    ),
  );

  testWidgets('takes no space until there is a failure', (tester) async {
    await tester.pumpWidget(app());
    expect(tester.getSize(find.byType(RefreshFailedBanner)).height, 0);
    await tester.pumpWidget(app(message: 'Failed'));
    await tester.pumpAndSettle();
    expect(find.text('Failed'), findsOneWidget);
  });

  testWidgets('Retry runs once and waits for the running attempt', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(app(message: 'Failed', onRetry: () => retries++));
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
    await tester.pumpWidget(
      app(message: 'Failed', isRetrying: true, onRetry: () => retries++),
    );
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('long German text and a second action fit at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = false;
    await tester.pumpWidget(
      app(
        message: 'Aktualisierung fehlgeschlagen. Gespeicherter Stand.',
        action: (label: 'Im Browser anzeigen', onPressed: () => opened = true),
        locale: const Locale('de'),
        textScale: 2,
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Im Browser anzeigen'));
    expect(opened, isTrue);
  });
}
