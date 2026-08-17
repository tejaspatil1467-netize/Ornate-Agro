import 'package:flutter_test/flutter_test.dart';
import 'package:ornate_agro/features/distribution/data/repositories/distribution_repository_impl.dart';
import 'package:ornate_agro/features/distribution/data/datasources/distribution_local_datasource.dart';
import 'package:ornate_agro/features/distribution/domain/repositories/distribution_repository.dart';
import 'package:ornate_agro/shared/domain/entities/distribution_entity.dart';

// Manual mock — no build_runner needed.
class MockLocalDataSource implements DistributionLocalDataSource {
  DistributionEntity? mockEntity;
  DistributionEntity? updatedEntity;

  @override
  Future<DistributionEntity?> getDistributionById(String id) async {
    return mockEntity;
  }

  @override
  Future<void> updateDistribution(DistributionEntity entity) async {
    updatedEntity = entity;
  }

  // Not implemented methods
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ---------------------------------------------------------------------------
// Pure helper that mirrors the filter logic in yield_tracking_page.dart and
// notification_panel.dart — keeps tests free of Flutter widget dependencies.
// ---------------------------------------------------------------------------
enum YieldCategory { pending, reminder, actionNeeded, fulfilled }

YieldCategory categorise(DistributionEntity d, DateTime now) {
  if (d.outstandingQuantity <= 0) return YieldCategory.fulfilled;

  final dueDate = d.expectedYieldDueDate;
  final overdueThreshold = dueDate.add(const Duration(days: 14));

  if (now.isBefore(dueDate)) return YieldCategory.pending;
  if (now.isAfter(overdueThreshold) || now.isAtSameMomentAs(overdueThreshold)) {
    return YieldCategory.actionNeeded;
  }
  return YieldCategory.reminder;
}

// Auto-blacklist trigger (classification service logic)
bool shouldAutoBlacklist(DistributionEntity d, DateTime now) {
  if (d.outstandingQuantity <= 0) return false;
  final daysSinceDue = now.difference(d.expectedYieldDueDate).inDays;
  return daysSinceDue >= 20;
}

void main() {
  // -------------------------------------------------------------------------
  group('Yield Return Logic (repository)', () {
    late DistributionRepositoryImpl repository;
    late MockLocalDataSource mockDataSource;

    setUp(() {
      mockDataSource = MockLocalDataSource();
      repository = DistributionRepositoryImpl(mockDataSource);
    });

    test('Throws exception if returning quantity is <= 0', () async {
      expect(
        () => repository.recordYieldReturn(
            id: 'dist_1', quantityReturned: 0, staffId: 'staff_1'),
        throwsA(isA<DistributionException>()),
      );
    });

    test('Throws exception if returning more than outstanding', () async {
      mockDataSource.mockEntity = DistributionEntity(
        id: 'dist_1',
        farmerId: 'farmer_1',
        seedType: 'Wheat',
        quantityDistributed: 100,
        distributionDate: DateTime.now(),
        expectedYieldDueDate: DateTime.now().add(const Duration(days: 30)),
        recordedByStaffId: 'staff_1',
        status: DistributionStatus.pending,
        quantityReturned: 20, // 80 outstanding
      );

      expect(
        () => repository.recordYieldReturn(
            id: 'dist_1', quantityReturned: 81, staffId: 'staff_1'),
        throwsA(isA<DistributionException>()),
      );
    });

    test('Records partial return properly', () async {
      mockDataSource.mockEntity = DistributionEntity(
        id: 'dist_1',
        farmerId: 'farmer_1',
        seedType: 'Wheat',
        quantityDistributed: 100,
        distributionDate: DateTime.now(),
        expectedYieldDueDate: DateTime.now().add(const Duration(days: 30)),
        recordedByStaffId: 'staff_1',
        status: DistributionStatus.pending,
        quantityReturned: 20, // 80 outstanding
      );

      final updated = await repository.recordYieldReturn(
          id: 'dist_1', quantityReturned: 30, staffId: 'staff_1');

      expect(updated.quantityReturned, 50); // 20 previous + 30 new
      expect(updated.status, DistributionStatus.partiallyFulfilled);
      expect(mockDataSource.updatedEntity, updated);
    });

    test('Records full return properly and updates status to fulfilled',
        () async {
      mockDataSource.mockEntity = DistributionEntity(
        id: 'dist_1',
        farmerId: 'farmer_1',
        seedType: 'Wheat',
        quantityDistributed: 100,
        distributionDate: DateTime.now(),
        expectedYieldDueDate: DateTime.now().add(const Duration(days: 30)),
        recordedByStaffId: 'staff_1',
        status: DistributionStatus.partiallyFulfilled,
        quantityReturned: 50, // 50 outstanding
      );

      final updated = await repository.recordYieldReturn(
          id: 'dist_1', quantityReturned: 50, staffId: 'staff_1');

      expect(updated.quantityReturned, 100);
      expect(updated.status, DistributionStatus.fulfilled);
      expect(mockDataSource.updatedEntity, updated);
    });
  });

  // -------------------------------------------------------------------------
  group('Category filter — 6 specification scenarios', () {
    final baseDate = DateTime(2026, 1, 1); // fixed reference due date

    DistributionEntity dist({
      required double outstanding,
      required DateTime dueDate,
    }) =>
        DistributionEntity(
          id: 'x',
          farmerId: 'f',
          seedType: 'Rice',
          quantityDistributed: 100,
          quantityReturned: 100 - outstanding,
          distributionDate: dueDate.subtract(const Duration(days: 60)),
          expectedYieldDueDate: dueDate,
          recordedByStaffId: 'staff',
          status: outstanding <= 0
              ? DistributionStatus.fulfilled
              : DistributionStatus.pending,
        );

    // Scenario 1: today < dueDate → Pending
    test('Scenario 1: today before due date → Pending', () {
      final now = baseDate.subtract(const Duration(days: 1));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.pending);
    });

    // Scenario 2: today == dueDate → Reminder
    test('Scenario 2: today == due date → Reminder', () {
      final now = baseDate;
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.reminder);
    });

    // Scenario 3: today == dueDate + 10 days → still Reminder
    test('Scenario 3: today == due date + 10 days → Reminder', () {
      final now = baseDate.add(const Duration(days: 10));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.reminder);
    });

    // Scenario 4: today == dueDate + 14 days → Action Needed (Overdue)
    test('Scenario 4: today == due date + 14 days → Action Needed', () {
      final now = baseDate.add(const Duration(days: 14));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.actionNeeded);
    });

    // Scenario 5: today == dueDate + 20 days → Action Needed + auto-blacklist
    test('Scenario 5: today == due date + 20 days → Action Needed + Blacklist trigger', () {
      final now = baseDate.add(const Duration(days: 20));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.actionNeeded);
      expect(shouldAutoBlacklist(d, now), isTrue);
    });

    // Scenario 6: outstandingQty == 0 → Fulfilled
    test('Scenario 6: outstanding quantity == 0 → Fulfilled', () {
      final now = baseDate.add(const Duration(days: 30));
      final d = dist(outstanding: 0, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.fulfilled);
      expect(shouldAutoBlacklist(d, now), isFalse);
    });

    // Extra: Scenario 5 boundary — dueDate + 13 days still Reminder
    test('Boundary: due date + 13 days → still Reminder', () {
      final now = baseDate.add(const Duration(days: 13));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.reminder);
    });

    // Extra: Scenario 4 boundary — dueDate + 19 days Overdue but NOT blacklist
    test('Boundary: due date + 19 days → Action Needed, no blacklist trigger', () {
      final now = baseDate.add(const Duration(days: 19));
      final d = dist(outstanding: 50, dueDate: baseDate);
      expect(categorise(d, now), YieldCategory.actionNeeded);
      expect(shouldAutoBlacklist(d, now), isFalse);
    });
  });
}
