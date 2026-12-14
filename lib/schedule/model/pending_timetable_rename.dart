typedef TimetableRenameKey = (
  String sourceIdentity,
  String oldTitle,
  String newTitle,
);

class PendingTimetableRename {
  static const int statusPending = 0;
  static const int statusDismissed = 1;

  final String sourceIdentity;
  final String oldTitle;
  final String newTitle;
  final DateTime candidateStart;
  final DateTime candidateEnd;
  final DateTime createdAt;

  const PendingTimetableRename({
    required this.sourceIdentity,
    required this.oldTitle,
    required this.newTitle,
    required this.candidateStart,
    required this.candidateEnd,
    required this.createdAt,
  });

  TimetableRenameKey get key => (sourceIdentity, oldTitle, newTitle);

  Map<String, Object?> toRow({int status = statusPending}) => {
    'sourceIdentity': sourceIdentity,
    'oldTitle': oldTitle,
    'newTitle': newTitle,
    'candidateStart': candidateStart.millisecondsSinceEpoch,
    'candidateEnd': candidateEnd.millisecondsSinceEpoch,
    'status': status,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory PendingTimetableRename.fromRow(Map<String, Object?> row) =>
      PendingTimetableRename(
        sourceIdentity: row['sourceIdentity'] as String,
        oldTitle: row['oldTitle'] as String,
        newTitle: row['newTitle'] as String,
        candidateStart: DateTime.fromMillisecondsSinceEpoch(
          row['candidateStart'] as int,
        ),
        candidateEnd: DateTime.fromMillisecondsSinceEpoch(
          row['candidateEnd'] as int,
        ),
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt'] as int),
      );
}

class AutoAppliedTimetableRename {
  final String sourceIdentity;
  final String oldTitle;
  final String newTitle;
  final bool included;
  final bool newlyAdded;

  const AutoAppliedTimetableRename({
    required this.sourceIdentity,
    required this.oldTitle,
    required this.newTitle,
    required this.included,
    this.newlyAdded = true,
  });

  TimetableRenameKey get key => (sourceIdentity, oldTitle, newTitle);
}
