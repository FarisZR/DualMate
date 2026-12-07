import 'dart:core';

class SqlScripts {
  static const databaseMigrationScripts = [
    // Version 1 - init database
    [
      '''
CREATE TABLE IF NOT EXISTS ScheduleEntries
(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  start INTEGER,
  end INTEGER,
  title TEXT,
  details TEXT,
  professor TEXT,
  room TEXT,
  type INTEGER
);

''',
      '''
CREATE TABLE IF NOT EXISTS ScheduleQueryInformation
(
  start INTEGER,
  end INTEGER,
  queryTime INTEGER,
  PRIMARY KEY (start, end)
);
''',
    ],

    // Version 2 - Add DateEntries table
    [
      '''
CREATE TABLE IF NOT EXISTS DateEntries
(
  date INTEGER,
  comment TEXT,
  description TEXT,
  year TEXT,
  databaseName TEXT
);
''',
    ],

    // Version 3 - Add Schedule Entry filter table
    [
      '''
CREATE TABLE IF NOT EXISTS ScheduleEntryFilters
(
  title TEXT
);
''',
    ],

    // Version 4 - Add Canteen meals table
    [
      '''
CREATE TABLE IF NOT EXISTS canteen_meals
(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  date INTEGER,
  name TEXT,
  category TEXT,
  price REAL,
  notes TEXT,
  meal_types TEXT
);
''',
    ],

    // Version 5 - Class reminder rules and scheduled-notification manifest
    [
      '''
CREATE TABLE IF NOT EXISTS ClassReminderRules
(
  id TEXT PRIMARY KEY,
  scope INTEGER NOT NULL,
  canonicalTitle TEXT NOT NULL,
  offsetMinutes INTEGER NOT NULL,
  sourceIdentity TEXT NOT NULL,
  occurrenceStart INTEGER,
  occurrenceEnd INTEGER
);
''',
      '''
CREATE INDEX IF NOT EXISTS idx_class_reminder_rules_source_occurrence
ON ClassReminderRules(sourceIdentity, scope, occurrenceStart);
''',
      '''
CREATE TABLE IF NOT EXISTS ScheduledClassNotifications
(
  ruleId TEXT NOT NULL,
  occurrenceIdentity TEXT NOT NULL,
  sourceIdentity TEXT NOT NULL,
  notificationId INTEGER NOT NULL,
  scheduledTime INTEGER NOT NULL,
  classStart INTEGER NOT NULL,
  contentFingerprint TEXT NOT NULL,
  PRIMARY KEY (ruleId, occurrenceIdentity)
);
''',
      '''
CREATE INDEX IF NOT EXISTS idx_scheduled_class_notifications_window
ON ScheduledClassNotifications(sourceIdentity, classStart);
''',
    ],
    // Version 6 - Source-scoped timetable configuration and module choices.
    [
      "ALTER TABLE ScheduleEntries ADD COLUMN sourceIdentity TEXT NOT NULL DEFAULT ''",
      'CREATE INDEX idx_schedule_source_title ON ScheduleEntries(sourceIdentity, title)',
      '''CREATE TABLE TimetableSources (id TEXT PRIMARY KEY, label TEXT NOT NULL,
        type INTEGER NOT NULL, value TEXT NOT NULL, includeAll INTEGER NOT NULL,
        position INTEGER NOT NULL)''',
      '''CREATE TABLE TimetableModuleSelections (sourceIdentity TEXT NOT NULL,
        title TEXT NOT NULL, selected INTEGER NOT NULL, PRIMARY KEY(sourceIdentity, title))''',
      'CREATE TABLE TimetableConfigurationState (id INTEGER PRIMARY KEY, revision INTEGER NOT NULL DEFAULT 0)',
    ],
    // Version 7 - Remove unsupported source configurations and their cache.
    [
      'UPDATE TimetableConfigurationState SET revision=revision+1 WHERE EXISTS (SELECT 1 FROM TimetableSources WHERE type NOT IN (1,2,3))',
      'DELETE FROM ScheduleQueryInformation WHERE EXISTS (SELECT 1 FROM TimetableSources WHERE type NOT IN (1,2,3))',
      'DELETE FROM ScheduleEntries WHERE sourceIdentity IN (SELECT id FROM TimetableSources WHERE type NOT IN (1,2,3))',
      'DELETE FROM TimetableModuleSelections WHERE sourceIdentity IN (SELECT id FROM TimetableSources WHERE type NOT IN (1,2,3))',
      'DELETE FROM TimetableSources WHERE type NOT IN (1,2,3)',
    ],
    // Version 8 - Store the selection with the cache it owns.
    // A rollback to v2 keeps this table, and v2 may switch canteens without
    // updating it, so a repeated upgrade starts from the preferences again.
    [
      'DROP TABLE IF EXISTS CanteenCacheState',
      '''CREATE TABLE CanteenCacheState (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        locationId TEXT,
        revision INTEGER NOT NULL DEFAULT 0
      )''',
    ],
    // Version 9 - Keep the whole date entry in the offline cache.
    [
      'ALTER TABLE DateEntries ADD COLUMN endDate INTEGER',
      'ALTER TABLE DateEntries ADD COLUMN room TEXT',
    ],
    // Version 10 - Preserve renamed timetable events and track uncertain candidates.
    [
      'ALTER TABLE ScheduleEntries ADD COLUMN externalId TEXT',
      '''CREATE TABLE IF NOT EXISTS PendingTimetableRenames (
        sourceIdentity TEXT NOT NULL,
        oldTitle TEXT NOT NULL,
        newTitle TEXT NOT NULL,
        candidateStart INTEGER NOT NULL,
        candidateEnd INTEGER NOT NULL,
        status INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        PRIMARY KEY (sourceIdentity, oldTitle, newTitle)
      )''',
    ],
  ];
}
