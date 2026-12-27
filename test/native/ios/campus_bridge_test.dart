import 'dart:convert';
import 'dart:io';

import 'package:dualmate/common/appstart/app_initializer.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/background/background_work_scheduler.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/dualis/service/fake_account_dualis_scraper_decorator.dart';
import 'package:dualmate/native/ios/campus_bridge.dart';
import 'package:dualmate/native/ios/campus_snapshots.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../integration_test/ios_preview.dart' show seedCampus;

class _Documents extends PathProviderPlatform {
  final String path;
  _Documents(this.path);
  @override
  Future<String> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'occurrences keep their time, room and marker status across the bridge',
    () {
      final entry = ScheduleEntry(
        start: DateTime(2026, 10, 26, 9),
        end: DateTime(2026, 10, 26, 11),
        title: 'Klausurwoche',
        details: 'B5',
        professor: 'Doe',
        room: 'B 3',
        type: ScheduleEntryType.Exam,
      );
      final snapshot = eventSnapshot(entry);
      expect(snapshot['marker'], true);
      final widget =
          (widgetSnapshot(
                        [entry],
                        [],
                        start: DateTime(2026, 10, 26),
                        end: DateTime(2026, 11, 9),
                      )['events']
                      as List)
                  .single
              as Map;
      expect(
        widget.keys,
        unorderedEquals(['id', 'start', 'title', 'room', 'marker']),
      );
      expect(snapshot['room'], 'B 3');
      expect(snapshot['title'], 'Klausurwoche');
      expect(snapshot['start'], entry.start.millisecondsSinceEpoch);
      expect(
        occurrenceKey(entry),
        isNot(occurrenceKey(entry.copyWith(sourceIdentity: 'second'))),
      );
    },
  );
  test(
    'overlapping lectures share the time grid while markers stay above it',
    () {
      final entry = ScheduleEntry(
        start: DateTime(2026, 10, 26, 9),
        end: DateTime(2026, 10, 26, 11),
        title: 'Software Engineering',
        details: '',
        professor: '',
        room: '',
        type: ScheduleEntryType.Class,
      );
      final events = calendarEvents([
        entry,
        entry.copyWith(title: 'Maths'),
        entry.copyWith(title: 'Klausurwoche', type: ScheduleEntryType.Exam),
      ], (_) => null);
      expect(events[0]['left'], 0);
      expect(events[0]['right'], 0.5);
      expect(events[1]['left'], 0.5);
      expect(events[1]['right'], 1);
      expect(events.last.containsKey('left'), false);
    },
  );
  test(
    'iOS uses shared offline data, filtering, credentials and module drafts',
    () async {
      final dir = await Directory.systemTemp.createTemp('campus-test');
      addTearDown(() => dir.delete(recursive: true));
      PathProviderPlatform.instance = _Documents(dir.path);
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await initializeAppBase(false);
      final c = KiwiContainer();
      if (!isPerformanceFixtureMode)
        await c.resolve<ScheduleSourceProvider>().setupForIcal(
          'https://example.org/sample.ics',
        );
      await seedCampus();
      await initializeAppBackground(
        false,
        createWorkScheduler: createWorkScheduler,
      );
      final states = <String, Snapshot>{};
      final session = CampusSession(c, (topic, data) async {
        states[topic] = data;
      });
      await session.start();
      addTearDown(() {
        session.week.dispose();
        session.dates.dispose();
        session.menu.dispose();
        session.grades.dispose();
      });
      expect(states['settings']!['configured'], true);
      expect(states['settings']!['onboarding'], false);
      expect(states['settings']!['notify'], false);
      expect(states['settings']!['summary'], false);
      await session.handle('activity', {'active': true, 'schedule': true});
      expect(await session.preferences.getIsAppAttended(), true);
      await session.handle('activity', {'active': false, 'schedule': false});
      expect(await session.preferences.getIsAppAttended(), false);
      await expectLater(
        session.handle('setup', {'type': 'Ical', 'url': 'bad'}),
        throwsA(isA<PlatformException>()),
      );
      await session.handle('edit', {'action': 'open'});
      final source = (states['editor']!['sources'] as List).first;
      await session.handle('edit', {
        'action': 'toggle',
        'id': source['id'],
        'title': 'Datenbanken',
        'selected': false,
      });
      await session.handle('edit', {
        'action': 'rename',
        'id': source['id'],
        'label': 'TINF',
      });
      final renamed = (states['editor']!['sources'] as List).first;
      expect(renamed['name'], 'TINF');
      expect(renamed['id'], source['id']);
      expect(
        (renamed['modules'] as List).firstWhere(
          (m) => m['title'] == 'Datenbanken',
        )['selected'],
        false,
      );
      expect(states['editor']!['dirty'], true);
      expect(session.sources.timetables.first.includes('Datenbanken'), true);
      final day = DateTime.now().millisecondsSinceEpoch;
      await session.handle('week', {'day': day});
      await session.updateWidgets();
      expect((states['widgets']!['events'] as List).first['room'], isNotEmpty);
      final today = toStartOfDay(DateTime.now());
      expect(states['widgets']!['start'], today.millisecondsSinceEpoch);
      expect(
        states['widgets']!['end'],
        addDays(today, 14).millisecondsSinceEpoch,
      );
      final meals = states['widgets']!['meals'] as List;
      expect(meals, isNotEmpty);
      expect(
        (meals.first as Map).keys,
        unorderedEquals(['id', 'date', 'name', 'price']),
      );
      final week = states['week']!;
      expect((week['events'] as List).first['title'], isNotEmpty);
      expect(week['days'], session.week.clippedDateEnd!.weekday);
      expect(week['startHour'], session.week.displayStartHour);
      expect(week['endHour'], session.week.displayEndHour);

      final monday = toStartOfWeek(DateTime.now());
      for (final offset in [-7, 7, 0]) {
        final start = addDays(monday, offset);
        await session.handle('week', {'day': start.millisecondsSinceEpoch});
        await pumpEventQueue();
        final visible = states['week']!;
        // Swiping needs the weeks on both sides before they are opened.
        final nearby = (visible['nearby'] as List).cast<Snapshot>();
        expect(nearby.map((week) => week['start']), [
          addDays(start, -7).millisecondsSinceEpoch,
          addDays(start, 7).millisecondsSinceEpoch,
        ]);
        for (final week in nearby) {
          expect(week['loading'], (week['events'] as List).isEmpty);
          for (final entry in week['events'] as List) {
            final date = DateTime.fromMillisecondsSinceEpoch(entry['start']);
            expect(toStartOfWeek(date).millisecondsSinceEpoch, week['start']);
          }
        }
        expect(visible['start'], start.millisecondsSinceEpoch);
        final entries = visible['events'] as List;
        expect(entries, isNotEmpty);
        for (final entry in entries) {
          final date = DateTime.fromMillisecondsSinceEpoch(entry['start']);
          expect(toStartOfWeek(date), start);
          expect(date.weekday, lessThanOrEqualTo(visible['days'] as int));
        }
        if (offset != 0)
          states['week.${start.millisecondsSinceEpoch}'] = visible;
      }
      if (isPerformanceFixtureMode) {
        for (final offset in [-7, 7, 0]) {
          final start = addDays(monday, offset).millisecondsSinceEpoch;
          for (final filter in ['noPork', 'vegetarian', 'vegan', 'all']) {
            await session.handle('menu', {'day': start, 'filter': filter});
            final weekStart = addDays(monday, offset);
            // The neighbours load after the week the student is looking at. The
            // sample menu covers three weeks, so the outer ones miss one side.
            for (
              var attempt = 0;
              attempt < 100 &&
                  (states['menu']!['nearby'] as List)
                          .where((week) => week['loading'] == false)
                          .length <
                      (offset == 0 ? 2 : 1);
              attempt++
            ) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            final menu = states['menu']!;
            expect(menu['start'], start);
            final nearby = menu['nearby'] as List;
            expect(
              nearby.map((week) => week['start']),
              containsAll([
                for (final side in [-7, 7])
                  if ((offset + side).abs() <= 7)
                    addDays(weekStart, side).millisecondsSinceEpoch,
              ]),
            );
            for (final week in [menu, ...nearby]) {
              expect(week['filter'], filter);
              expect(week['location'], menu['location']);
              final meals = week['meals'] as List;
              if (week['loading'] == true) {
                expect(offset, isNot(0));
                expect(meals, isEmpty);
                continue;
              }
              expect(meals.length, switch (filter) {
                'vegan' => 5,
                'vegetarian' => 10,
                _ => 15,
              });
              for (final meal in meals) {
                final date = DateTime.fromMillisecondsSinceEpoch(meal['date']);
                expect(
                  toStartOfWeek(date).millisecondsSinceEpoch,
                  week['start'],
                );
              }
            }
            states['menu.$start.$filter'] = menu;
          }
        }
        await session.handle('dates', {});
        expect(states['dates']!['events'], isNotEmpty);
      }
      await session.handle('grades', {});
      await pumpEventQueue();
      for (
        var attempt = 0;
        attempt < 100 &&
            (!session.grades.hasStudyGrades ||
                session.grades.isLoadingCurrentSemester);
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(states['grades']!['state'], 'LoggedIn');
      expect(states['grades']!['gpa'], isNotNull);
      expect(
        jsonEncode(states),
        isNot(contains(FakeAccountDualisScraperDecorator.demoPassword)),
      );
      expect(jsonEncode(states), isNot(contains('sample.ics')));
      final output = Platform.environment['CAMPUS_SNAPSHOTS'];
      if (output != null && isPerformanceFixtureMode) {
        await File(output).writeAsString(jsonEncode(states));
      }
      await session.handle('logout', {});
      expect((await session.grades.loadCredentials()).allFieldsFilled(), false);
      expect(states['grades']!['all'], isEmpty);
      final event = (states['week']!['events'] as List).first;
      await session.handle('hide', {'id': event['id']});
      expect(session.sources.timetables.first.includes(event['title']), false);
      await session.updateWidgets();
      expect(
        (states['widgets']!['events'] as List).map((e) => e['title']),
        isNot(contains(event['title'])),
      );
      await session.handle('edit', {'action': 'open'});
      await session.handle('edit', {'action': 'remove', 'id': source['id']});
      await session.handle('edit', {'action': 'save'});
      expect(states['settings']!['configured'], false);
      await session.handle('setup', {
        'type': 'None',
        'location': states['settings']!['location'],
      });
      expect(states['settings']!['onboarding'], false);
      await session.handle('settings', {'theme': 'Dark'});
      expect(states['settings']!['theme'], 'Dark');
      expect(
        toStartOfWeek(DateTime.now()).millisecondsSinceEpoch,
        states['week']!['start'],
      );
    },
  );
}
