import 'package:dualmate/date_management/ui/viewmodels/date_management_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fetchedAt = DateTime(2026, 1, 27, 12);

  test('a Rapla window that was never fetched is stale', () {
    expect(isRaplaWindowFetchStale(null, fetchedAt), isTrue);
  });

  test('a Rapla window stays fresh for exactly 30 minutes', () {
    expect(
      isRaplaWindowFetchStale(
        fetchedAt,
        fetchedAt.add(const Duration(minutes: 30)),
      ),
      isFalse,
    );
    expect(
      isRaplaWindowFetchStale(
        fetchedAt,
        fetchedAt.add(const Duration(minutes: 30, microseconds: 1)),
      ),
      isTrue,
    );
  });

  test('a clock that moved back by more than 30 minutes refetches', () {
    expect(
      isRaplaWindowFetchStale(
        fetchedAt,
        fetchedAt.subtract(const Duration(minutes: 10)),
      ),
      isFalse,
    );
    expect(
      isRaplaWindowFetchStale(
        fetchedAt,
        fetchedAt.subtract(const Duration(minutes: 31)),
      ),
      isTrue,
    );
  });
}
