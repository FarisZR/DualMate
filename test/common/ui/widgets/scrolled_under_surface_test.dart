import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/widgets/scrolled_under_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final theme = ColorPalettes.buildTheme(AppTheme.Light);
  final atRest = theme.colorScheme.surface;
  final scrolled = ColorPalettes.headerColor(theme.colorScheme)
      .resolve({WidgetState.scrolledUnder});

  Color pinnedColor(WidgetTester tester) => tester
      .widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(ScrolledUnderSurface),
              matching: find.byType(ColoredBox),
            )
            .first,
      )
      .color;

  Color appBarColor(WidgetTester tester) => tester
      .widget<Material>(
        find
            .descendant(
              of: find.byType(AppBar),
              matching: find.byType(Material),
            )
            .first,
      )
      .color!;

  Widget list(String name) => ListView.builder(
    key: ValueKey(name),
    itemCount: 60,
    itemBuilder: (_, index) => SizedBox(height: 60, child: Text('$name$index')),
  );

  testWidgets('pinned controls change color together with the app bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: AppBar(title: const Text('Title')),
          body: Column(
            children: [
              const ScrolledUnderSurface(child: SizedBox(height: 48)),
              Expanded(child: list('a')),
            ],
          ),
        ),
      ),
    );
    expect(pinnedColor(tester), atRest);
    expect(appBarColor(tester), atRest);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(pinnedColor(tester), scrolled);
    expect(appBarColor(tester), scrolled);

    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(pinnedColor(tester), atRest);
    expect(appBarColor(tester), atRest);
  });

  testWidgets('unselected chips show the header behind them', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: ScrolledUnderSurface(
            child: FilterChip(label: const Text('Vegan'), onSelected: (_) {}),
          ),
        ),
      ),
    );
    final chip = tester.renderObject<RenderPhysicalShape>(
      find
          .descendant(
            of: find.byType(FilterChip),
            matching: find.byType(PhysicalShape),
          )
          .first,
    );
    expect(chip.color, Colors.transparent);
  });

  testWidgets('switching to a sibling page takes over its scroll position', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: AppBar(title: const Text('Title')),
          body: Column(
            children: [
              const ScrolledUnderSurface(child: SizedBox(height: 48)),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: selected,
                  builder: (_, page, _) => IndexedStack(
                    index: page,
                    children: [
                      for (final (index, name) in ['a', 'b'].indexed)
                        HeaderScrollSync(
                          selected: page == index,
                          child: list(name),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.drag(find.byKey(const ValueKey('a')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(pinnedColor(tester), scrolled);

    selected.value = 1;
    await tester.pumpAndSettle();
    expect(pinnedColor(tester), atRest);
    expect(appBarColor(tester), atRest);

    selected.value = 0;
    await tester.pumpAndSettle();
    expect(pinnedColor(tester), scrolled);
    expect(appBarColor(tester), scrolled);
  });
}
