import 'dart:ui' show SemanticsRole;

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('morphs while loading and stops for reduced motion', (
    tester,
  ) async {
    Future<void> show({required bool reducedMotion}) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [LocalizationDelegate()],
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reducedMotion),
          child: const Center(child: ExpressiveLoadingIndicator()),
        ),
      ),
    );
    ShapeDecoration shape() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(ExpressiveLoadingIndicator),
                        matching: find.byType(DecoratedBox),
                      )
                      .last,
                )
                .decoration
            as ShapeDecoration;

    await show(reducedMotion: false);
    final status = tester.getSemantics(find.byType(ExpressiveLoadingIndicator));
    expect(status.getSemanticsData().role, SemanticsRole.loadingSpinner);
    expect(status.label, 'Loading');
    final initial = shape();
    await tester.pump(const Duration(milliseconds: 325));
    expect(shape(), isNot(initial));
    expect(shape().shape, isNot(initial.shape));
    // Exercise the entire sequence, including the wrap back to its first shape.
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 325));
      expect(tester.takeException(), isNull);
    }
    await show(reducedMotion: true);
    await tester.pumpAndSettle();
    final still = shape();
    await tester.pump(const Duration(seconds: 1));
    expect(shape(), still);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await show(reducedMotion: false);
    await tester.pump(const Duration(milliseconds: 325));
    expect(shape().shape, isNot(still.shape));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracks explicit progress without ticking until indeterminate', (
    tester,
  ) async {
    Future<void> show(double? progress) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [LocalizationDelegate()],
        home: Center(child: ExpressiveLoadingIndicator(progress: progress)),
      ),
    );
    ShapeDecoration shape() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(ExpressiveLoadingIndicator),
                        matching: find.byType(DecoratedBox),
                      )
                      .last,
                )
                .decoration
            as ShapeDecoration;

    await show(0.2);
    await tester.pumpAndSettle();
    final early = shape();
    expect(tester.binding.hasScheduledFrame, isFalse);

    await show(0.8);
    await tester.pumpAndSettle();
    final pulled = shape();
    expect(pulled.shape, isNot(early.shape));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await show(null);
    await tester.pump(const Duration(milliseconds: 325));
    expect(shape().shape, isNot(pulled.shape));

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
