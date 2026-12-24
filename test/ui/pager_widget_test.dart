import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/ui/pager_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';

import '../support/in_memory_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    KiwiContainer().clear();
  });

  tearDown(() {
    KiwiContainer().clear();
  });

  testWidgets('tab selection is immediate and persisted after the frame', (
    tester,
  ) async {
    final preferencesAccess = _TrackingPreferencesAccess();
    KiwiContainer().registerInstance<PreferencesProvider>(
      PreferencesProvider(preferencesAccess, InMemorySecureStorageAccess()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PagerWidget(
          pagesId: 'dualis_pager',
          pages: [
            PageDefinition(
              text: 'Overview',
              builder: (_) => const Text('overview_content'),
            ),
            PageDefinition(
              text: 'Exams',
              builder: (_) => const Text('exams_content'),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(TabBar), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('page_tab_1'))).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    expect(find.byKey(const ValueKey('page_tab_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('page_tab_1')), findsOneWidget);
    await tester.tap(find.text('Exams'));
    expect(preferencesAccess.writes, isEmpty);

    await tester.pumpAndSettle();
    expect(find.text('exams_content'), findsOneWidget);
    expect(preferencesAccess.writes, hasLength(1));
    expect(preferencesAccess.writes.single.key, 'dualis_pager_active_page');
    expect(preferencesAccess.writes.single.value, 1);

    await tester.fling(find.byType(TabBarView), const Offset(580, 0), 1500);

    await tester.pumpAndSettle();
    expect(find.text('overview_content'), findsOneWidget);

    expect(
      preferencesAccess.writes.map((entry) => entry.key),
      everyElement('dualis_pager_active_page'),
    );
    expect(preferencesAccess.writes.map((entry) => entry.value), <Object>[
      1,
      0,
    ]);
  });

  testWidgets(
    'reduced motion switches the content and selection in one frame',
    (tester) async {
      KiwiContainer().registerInstance<PreferencesProvider>(
        PreferencesProvider(
          _TrackingPreferencesAccess(),
          InMemorySecureStorageAccess(),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: PagerWidget(
              pages: [
                PageDefinition(
                  text: 'Overview',
                  builder: (_) => const Text('overview_content'),
                ),
                PageDefinition(
                  text: 'Exams',
                  builder: (_) => const Text('exams_content'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Exams'));
      await tester.pump();
      expect(tester.getTopLeft(find.text('exams_content')).dx, 0);
      expect(find.text('overview_content'), findsNothing);
    },
  );

  testWidgets('labels stay on one line with equal buttons at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KiwiContainer().registerInstance<PreferencesProvider>(
      PreferencesProvider(
        _TrackingPreferencesAccess(),
        InMemorySecureStorageAccess(),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          child: PagerWidget(
            pages: [
              for (final label in ['Notenübersicht', 'Prüfungen'])
                PageDefinition(
                  text: label,
                  icon: Icons.school,
                  builder: (_) => const SizedBox(),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final first = tester.getSize(find.byKey(const ValueKey('page_tab_0')));
    expect(first, tester.getSize(find.byKey(const ValueKey('page_tab_1'))));
    for (final label in ['Notenübersicht', 'Prüfungen']) {
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.size.height, lessThan(2 * text.text.style!.fontSize! * 2));
    }
  });

  testWidgets('pending tab selection persists when pager is disposed', (
    tester,
  ) async {
    final preferencesAccess = _TrackingPreferencesAccess();
    KiwiContainer().registerInstance<PreferencesProvider>(
      PreferencesProvider(preferencesAccess, InMemorySecureStorageAccess()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PagerWidget(
          pagesId: 'dualis_pager',
          pages: [
            PageDefinition(
              text: 'Overview',
              builder: (_) => const Text('overview_content'),
            ),
            PageDefinition(
              text: 'Exams',
              builder: (_) => const Text('exams_content'),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('page_tab_1')));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(preferencesAccess.writes, hasLength(1));
    expect(preferencesAccess.writes.single.key, 'dualis_pager_active_page');
    expect(preferencesAccess.writes.single.value, 1);
  });

  testWidgets('rapid tab selections persist only the latest page', (
    tester,
  ) async {
    final preferencesAccess = _TrackingPreferencesAccess();
    KiwiContainer().registerInstance<PreferencesProvider>(
      PreferencesProvider(preferencesAccess, InMemorySecureStorageAccess()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PagerWidget(
          pagesId: 'dualis_pager',
          pages: [
            PageDefinition(
              text: 'Overview',
              builder: (_) => const Text('overview_content'),
            ),
            PageDefinition(
              text: 'Exams',
              builder: (_) => const Text('exams_content'),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('page_tab_1')));
    await tester.tap(find.byKey(const ValueKey('page_tab_0')));
    expect(preferencesAccess.writes, isEmpty);

    await tester.pump();

    expect(preferencesAccess.writes, hasLength(1));
    expect(preferencesAccess.writes.single.key, 'dualis_pager_active_page');
    expect(preferencesAccess.writes.single.value, 0);
  });
}

class _TrackingPreferencesAccess extends PreferencesAccess {
  final List<MapEntry<String, Object>> writes = <MapEntry<String, Object>>[];

  @override
  Future<void> set<T>(String key, T value) async {
    writes.add(MapEntry<String, Object>(key, value as Object));
  }

  @override
  Future<T?> get<T>(String key) async => null;
}
