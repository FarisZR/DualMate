import 'dart:async';

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/ui/widgets/expressive_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}'.split('.').last);
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Widget app({
    Future<bool> Function()? onRefresh,
    bool isLoading = false,
    bool showWithoutDelay = false,
  }) => MaterialApp(
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en')],
    home: Scaffold(
      body: ExpressiveRefresh(
        onRefresh: onRefresh ?? () async => true,
        isLoading: isLoading,
        showWithoutDelay: showWithoutDelay,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [SizedBox(height: 80, child: Text('row'))],
        ),
      ),
    ),
  );
  final indicator = find.byType(ExpressiveLoadingIndicator);

  for (final succeeds in [true, false]) {
    testWidgets('a pull is confirmed, and its end is felt (ok: $succeeds)', (
      tester,
    ) async {
      final done = Completer<bool>();
      var refreshes = 0;
      await tester.pumpWidget(
        app(
          onRefresh: () {
            refreshes++;
            return done.future;
          },
        ),
      );
      expect(indicator, findsNothing);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('row')),
      );
      await gesture.moveBy(const Offset(0, 60));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      final partial = tester.widget<ExpressiveLoadingIndicator>(indicator);
      expect(partial.progress, inExclusiveRange(0, 1));
      expect(haptics, isEmpty);

      await gesture.moveBy(const Offset(0, 200));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(refreshes, 1);
      expect(indicator, findsOneWidget);
      expect(haptics, ['mediumImpact']);

      done.complete(succeeds);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(indicator, findsNothing);
      expect(haptics, [
        'mediumImpact',
        succeeds ? 'successNotification' : 'errorNotification',
      ]);
    });
  }

  testWidgets('a short pull does nothing', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(
      app(
        onRefresh: () async {
          refreshes++;
          return true;
        },
      ),
    );
    await tester.drag(find.text('row'), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(refreshes, 0);
    expect(haptics, isEmpty);
    expect(indicator, findsNothing);
  });

  testWidgets('short background loads never flash the indicator', (
    tester,
  ) async {
    await tester.pumpWidget(app(isLoading: true));
    await tester.pump(const Duration(milliseconds: 150));
    expect(indicator, findsNothing);
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 400));
    expect(indicator, findsNothing);

    await tester.pumpWidget(app(isLoading: true));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 50));
    expect(indicator, findsOneWidget);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(indicator, findsNothing);
  });

  testWidgets('an empty page shows the indicator at once', (tester) async {
    await tester.pumpWidget(app(isLoading: true, showWithoutDelay: true));
    await tester.pump(const Duration(milliseconds: 16));
    expect(indicator, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
