import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/ui/customization/timetable_customization_view_model.dart';
import 'package:flutter/services.dart';
import 'package:kiwi/kiwi.dart';

import 'campus_snapshots.dart';

class TimetableEditor {
  final KiwiContainer container;
  TimetableEditor(this.container);
  TimetableCustomizationViewModel? _draft;

  Future<Snapshot> edit(Map<String, dynamic> args) async {
    if (args['action'] == 'open') {
      _draft?.dispose();
      final draft = _draft = TimetableCustomizationViewModel(
        repository: container.resolve(),
        sourceProvider: container.resolve(),
        reminders: container.resolve<ClassReminderController>(),
        widgets: container.resolve<WidgetHelper>(),
        notifications: container.resolve<NotificationApi>(),
      );
      await draft.load();
      if (draft.loadFailed) throw PlatformException(code: 'unavailable');
    }
    final draft = _draft!;
    TimetableConfiguration selected() =>
        draft.sources.firstWhere((s) => s.id == args['id']);
    switch (args['action']) {
      case 'toggle':
        draft.toggle(selected(), args['title'], args['selected']);
      case 'remove':
        draft.remove(selected());
      case 'refresh':
        await draft.refreshModules(selected());
      case 'rename':
        final old = selected();
        final label = (args['label'] as String).trim();
        await draft.put(
          TimetableConfiguration(
            id: old.id,
            label: label.isEmpty
                ? TimetableRepository.labelFor(old.type, old.value)
                : label,
            type: old.type,
            value: old.value,
            includeAll: old.includeAll,
            exceptions: old.exceptions,
          ),
          replacingId: old.id,
        );
      case 'put':
        await _put(draft, args);
      case 'save':
        if (draft.sourcesWithoutSelectedClasses.isNotEmpty)
          throw PlatformException(code: 'empty');
        await draft.save();
    }
    return editorSnapshot(draft);
  }

  Future<void> _put(
    TimetableCustomizationViewModel draft,
    Map<String, dynamic> args,
  ) async {
    final type = ScheduleSourceType.values.byName(args['type']);
    final old = draft.sources.where((s) => s.id == args['id']).firstOrNull;
    final primary = draft.sources.isEmpty || draft.sources.first == old;
    if (type == ScheduleSourceType.Dualis && !primary)
      throw PlatformException(code: 'login');
    final credentials = type == ScheduleSourceType.Dualis
        ? Credentials(args['username'], args['password'])
        : null;
    final value = credentials?.username ?? (args['url'] as String).trim();
    final id = ScheduleSourceIdentity.create(type, value);
    final label = (args['label'] as String).trim();
    final source = TimetableConfiguration(
      id: id,
      type: type,
      value: value,
      includeAll: old?.includeAll ?? primary,
      exceptions: old?.id == id ? old!.exceptions : {},
      label: label.isEmpty ? TimetableRepository.labelFor(type, value) : label,
    );
    final remote = await draft.sourceProvider.createSource(
      source,
      dualisCredentials: credentials,
    );
    if (!remote.canQuery())
      throw PlatformException(code: credentials == null ? 'url' : 'login');
    await draft.put(
      source,
      replacingId: old?.id,
      dualisCredentials: credentials,
    );
  }
}
