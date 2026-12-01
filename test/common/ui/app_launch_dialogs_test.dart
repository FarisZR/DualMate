import 'package:dualmate/common/ui/app_launch_dialogs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Later keeps the exact alarm prompt away until the deferral ends', () {
    final now = DateTime(2026, 12, 1, 10);
    expect(
      shouldShowExactAlarmDialog(
        appLaunchCounter: 1,
        deferredUntil: null,
        now: now,
      ),
      isTrue,
    );
    expect(
      shouldShowExactAlarmDialog(
        appLaunchCounter: 5,
        deferredUntil: now.add(const Duration(days: 29)),
        now: now,
      ),
      isFalse,
    );
    expect(
      shouldShowExactAlarmDialog(
        appLaunchCounter: 5,
        deferredUntil: now,
        now: now,
      ),
      isTrue,
    );
    expect(
      shouldShowExactAlarmDialog(
        appLaunchCounter: 0,
        deferredUntil: null,
        now: now,
      ),
      isFalse,
    );
  });
}
