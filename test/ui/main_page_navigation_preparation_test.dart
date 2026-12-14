import 'dart:async';

import 'package:animations/animations.dart';

import 'package:dualmate/common/appstart/interaction_idle_coordinator.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/ui/main_page.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:dualmate/ui/navigation/section_visibility.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  _navigationBackTest();
  testWidgets('each mounted section sees only its own visibility', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final coordinator = InteractionIdleCoordinator();
    // Non-standard order: the observed sections are not at fixed slots.
    final first = _FakeEntry('first');
    final schedule = _FakeEntry('schedule');
    final dualis = _FakeEntry('dualis');
    await tester.pumpWidget(
      _buildApp(
        MainPage(
          initialRoute: 'schedule',
          showAppLaunchDialogs: false,
          entries: [first, schedule, dualis],
          interactionCoordinator: coordinator,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(schedule.visibility, [true]);
    expect(first.visibility, isEmpty);

    await tester.tap(find.byKey(const ValueKey('destination_dualis')));
    await tester.pumpAndSettle();
    expect(schedule.visibility, [true, false]);
    expect(dualis.visibility, [true]);

    await tester.tap(find.byKey(const ValueKey('destination_schedule')));
    await tester.pump();
    final observedAfterTap = schedule.visibilityBuilds;
    await tester.pumpAndSettle();
    // Fade frames do not rebuild section dependents.
    expect(schedule.visibilityBuilds, observedAfterTap);
    expect(schedule.visibility, [true, false, true]);
    expect(dualis.visibility, [true, false]);
    expect(schedule.buildCount, 1);
    expect(dualis.buildCount, 1);
    coordinator.dispose();
  });
  testWidgets(
    'direct navigation mounts a section once and preserves it on return',
    (tester) async {
      _usePhoneViewport(tester);
      final coordinator = InteractionIdleCoordinator();
      final schedule = _FakeEntry('schedule');
      final heavy = _FakeEntry('heavy');

      await tester.pumpWidget(
        _buildApp(
          MainPage(
            initialRoute: 'schedule',
            showAppLaunchDialogs: false,
            entries: [schedule, heavy],
            interactionCoordinator: coordinator,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump();
      expect(schedule.buildCount, 1);

      await tester.tap(find.byKey(const ValueKey<String>('destination_heavy')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(heavy.buildCount, 1);
      expect(find.byType(FadeThroughTransition), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 100));
      final incoming = tester.widget<FadeThroughTransition>(
        find.byType(FadeThroughTransition).last,
      );
      expect(incoming.animation.value, inExclusiveRange(0, 1));
      for (final route in ['schedule', 'heavy']) {
        final transition = find.ancestor(
          of: find.byKey(ValueKey('main_section_$route')),
          matching: find.byType(FadeThroughTransition),
        );
        expect(
          find.descendant(
            of: transition,
            matching: find.widgetWithText(AppBar, route),
          ),
          findsOneWidget,
        );
      }
      bool ticking(String route) => TickerMode.valuesOf(
        tester.element(
          find.byKey(ValueKey('main_section_$route'), skipOffstage: false),
        ),
      ).enabled;
      expect(ticking('schedule'), isFalse);
      expect(ticking('heavy'), isTrue);
      await tester.tap(find.byKey(const ValueKey('destination_schedule')));
      await tester.pumpAndSettle();
      expect(schedule.buildCount, 1);
      expect(ticking('schedule'), isTrue);
      expect(ticking('heavy'), isFalse);
      expect(find.byType(FadeThroughTransition), findsOneWidget);
      await tester.pump();
      await tester.pump();
      expect(heavy.buildCount, 1);

      coordinator.dispose();
    },
  );

  testWidgets('visible destinations do not prepare cold sections', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final coordinator = InteractionIdleCoordinator();
    final schedule = _FakeEntry('schedule');
    final heavy = _FakeEntry('heavy');

    await tester.pumpWidget(
      _buildApp(
        MainPage(
          initialRoute: 'schedule',
          showAppLaunchDialogs: false,
          entries: [schedule, heavy],
          interactionCoordinator: coordinator,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump();

    expect(heavy.preparationStarted, isFalse);
    expect(heavy.buildCount, 0);
    coordinator.dispose();
  });

  testWidgets('cold navigation does not wait for preparation to finish', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final coordinator = InteractionIdleCoordinator();
    final preparationGate = Completer<void>();
    final schedule = _FakeEntry('schedule');
    final heavy = _FakeEntry('heavy', preparationGate: preparationGate);

    await tester.pumpWidget(
      _buildApp(
        MainPage(
          initialRoute: 'schedule',
          showAppLaunchDialogs: false,
          entries: [schedule, heavy],
          interactionCoordinator: coordinator,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump();
    expect(schedule.buildCount, 1);

    await tester.tap(find.byKey(const ValueKey<String>('destination_heavy')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (var index = 0; index < 7; index++) {
      await tester.pump();
    }

    expect(heavy.preparationStarted, isTrue);
    expect(heavy.preparationCompleted, isFalse);
    expect(heavy.buildCount, 1);
    expect(
      find.byKey(const ValueKey<String>('main_section_heavy')),
      findsOneWidget,
    );

    preparationGate.complete();
    await tester.pump();
    coordinator.dispose();
  });

  testWidgets('scroll interaction lease is released after scrolling', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final coordinator = InteractionIdleCoordinator();
    final schedule = _FakeEntry('schedule', scrollable: true);

    await tester.pumpWidget(
      _buildApp(
        MainPage(
          initialRoute: 'schedule',
          showAppLaunchDialogs: false,
          entries: [schedule],
          interactionCoordinator: coordinator,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump();

    await tester.drag(
      find.byKey(const ValueKey<String>('scrollable_schedule')),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();

    expect(coordinator.hasActiveInteraction, isFalse);
    coordinator.dispose();
  });
}

void _navigationBackTest() {
  testWidgets('Android Back returns to schedule before leaving the app', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final coordinator = InteractionIdleCoordinator();
    final schedule = _FakeEntry('schedule');
    await tester.pumpWidget(
      _buildApp(
        MainPage(
          initialRoute: 'schedule',
          showAppLaunchDialogs: false,
          entries: [schedule, _FakeEntry('heavy')],
          interactionCoordinator: coordinator,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    final route = ModalRoute.of(tester.element(find.byType(MainPage)))!;
    expect(route.popDisposition, RoutePopDisposition.bubble);

    await tester.tap(find.byKey(const ValueKey('destination_heavy')));
    await tester.pumpAndSettle();
    expect(route.popDisposition, RoutePopDisposition.doNotPop);

    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(handled, isTrue);
    expect(find.byKey(const ValueKey('main_section_schedule')), findsOneWidget);
    expect(find.byType(MainPage), findsOneWidget);
    expect(route.popDisposition, RoutePopDisposition.bubble);
    coordinator.dispose();
  });
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _buildApp(Widget home) {
  return MaterialApp(
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      DefaultCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('de')],
    home: home,
  );
}

class _FakeEntry extends NavigationEntry<_FakeViewModel> {
  _FakeEntry(this._route, {this.preparationGate, this.scrollable = false});

  final String _route;
  final Completer<void>? preparationGate;
  final bool scrollable;
  int buildCount = 0;
  int visibilityBuilds = 0;
  final List<bool> visibility = <bool>[];
  bool preparationStarted = false;
  bool preparationCompleted = false;

  @override
  String get route => _route;

  @override
  String title(BuildContext context) => _route;

  @override
  Widget icon(BuildContext context) => const Icon(Icons.circle);

  @override
  _FakeViewModel initViewModel() => _FakeViewModel();

  @override
  Future<void> prepareSection() async {
    preparationStarted = true;
    final gate = preparationGate;
    if (gate != null) {
      await gate.future;
    }
    preparationCompleted = true;
  }

  @override
  Widget build(BuildContext context) {
    buildCount++;
    if (scrollable) {
      return ListView.builder(
        key: ValueKey<String>('scrollable_$_route'),
        itemCount: 40,
        itemBuilder: (_, index) =>
            SizedBox(height: 48, child: Text('$_route-$index')),
      );
    }
    return Builder(
      builder: (context) {
        visibilityBuilds++;
        final active = SectionVisibility.of(context);
        if (visibility.isEmpty || visibility.last != active) {
          visibility.add(active);
        }
        return Text(_route);
      },
    );
  }
}

class _FakeViewModel extends BaseViewModel {}
