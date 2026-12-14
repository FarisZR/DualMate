import 'dart:async';

import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('concurrent preparation shares one run and one view model', () async {
    final gate = Completer<void>();
    final entry = _FakeNavigationEntry(gates: [gate]);

    final first = entry.prepare();
    final second = entry.prepare();

    expect(identical(first, second), isTrue);
    expect(entry.events, ['viewModel', 'prepare']);
    gate.complete();
    await first;
    await entry.prepare();
    expect(entry.events, ['viewModel', 'prepare', 'prepared']);
  });

  test('a failed preparation is retried by the next request', () async {
    final failing = Completer<void>();
    final entry = _FakeNavigationEntry(
      gates: [failing, Completer()..complete()],
    );

    final firstAttempt = entry.prepare();
    failing.completeError(StateError('offline'));
    await expectLater(firstAttempt, throwsStateError);

    await entry.prepare();
    expect(entry.events, ['viewModel', 'prepare', 'prepare', 'prepared']);
    expect(entry.createdViewModels, hasLength(1));
  });

  test('a synchronous preparation failure is retried too', () async {
    final entry = _FakeNavigationEntry(failSynchronouslyOnce: true);

    await expectLater(entry.prepare(), throwsStateError);
    await entry.prepare();

    expect(entry.events, ['viewModel', 'prepare', 'prepare', 'prepared']);
  });

  test('a disposed view model is replaced and prepared again', () async {
    final entry = _FakeNavigationEntry();
    await entry.prepare();
    final disposed = entry.viewModel()..dispose();

    await entry.prepare();

    expect(entry.createdViewModels, hasLength(2));
    expect(identical(entry.viewModel(), disposed), isFalse);
    expect(entry.events, [
      'viewModel',
      'prepare',
      'prepared',
      'viewModel',
      'prepare',
      'prepared',
    ]);
  });

  testWidgets('preparation never builds the section', (tester) async {
    final entry = _FakeNavigationEntry();
    await entry.prepare();

    expect(entry.events, isNot(contains('build')));
    expect(find.text('section'), findsNothing);
  });

  testWidgets(
    'activation builds at once and keeps its view model when preparation '
    'finishes later',
    (tester) async {
      final gate = Completer<void>();
      final entry = _FakeNavigationEntry(gates: [gate]);
      final preparation = entry.prepare();

      await tester.pumpWidget(
        MaterialApp(home: Builder(builder: entry.activate)),
      );
      expect(find.text('section'), findsOneWidget);
      final provided = Provider.of<_FakeViewModel>(
        tester.element(find.text('section')),
        listen: false,
      );

      gate.complete();
      await preparation;
      await tester.pump();

      expect(identical(provided, entry.viewModel()), isTrue);
      expect(entry.createdViewModels, hasLength(1));
      expect(entry.events.where((event) => event == 'build'), hasLength(1));
    },
  );

  testWidgets('activation before preparation reuses the active view model', (
    tester,
  ) async {
    final entry = _FakeNavigationEntry();
    await tester.pumpWidget(
      MaterialApp(home: Builder(builder: entry.activate)),
    );

    await entry.prepare();
    await tester.pump();

    expect(entry.createdViewModels, hasLength(1));
    expect(entry.events, ['viewModel', 'build', 'prepare', 'prepared']);
  });
}

class _FakeNavigationEntry extends NavigationEntry<_FakeViewModel> {
  _FakeNavigationEntry({
    List<Completer<void>> gates = const [],
    this.failSynchronouslyOnce = false,
  }) : _gates = List.of(gates);

  bool failSynchronouslyOnce;

  final List<Completer<void>> _gates;
  final List<String> events = <String>[];
  final List<_FakeViewModel> createdViewModels = <_FakeViewModel>[];

  @override
  String get route => 'fake';

  @override
  String title(BuildContext context) => 'Fake';

  @override
  Widget icon(BuildContext context) => const Icon(Icons.circle);

  @override
  _FakeViewModel initViewModel() {
    events.add('viewModel');
    final model = _FakeViewModel();
    createdViewModels.add(model);
    return model;
  }

  @override
  Future<void> prepareSection() {
    events.add('prepare');
    if (failSynchronouslyOnce) {
      failSynchronouslyOnce = false;
      throw StateError('not ready');
    }
    return _awaitGate();
  }

  Future<void> _awaitGate() async {
    if (_gates.isNotEmpty) await _gates.removeAt(0).future;
    events.add('prepared');
  }

  @override
  Widget build(BuildContext context) {
    events.add('build');
    return const Text('section');
  }
}

class _FakeViewModel extends BaseViewModel {}
