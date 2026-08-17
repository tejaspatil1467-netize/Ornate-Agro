import 'package:flutter/foundation.dart';
import '../../shared/domain/entities/distribution_entity.dart';

/// The mutually-exclusive stage of a single distribution.
///
/// Calculated dynamically from [outstandingQuantity] and date math only.
/// The stored [DistributionStatus] field is NEVER used to decide stage.
enum DistributionStage {
  /// Outstanding > 0 AND today < expectedReturnDate
  pending,

  /// Outstanding > 0 AND expectedReturnDate <= today < expectedReturnDate + 14d
  reminder,

  /// Outstanding > 0 AND today >= expectedReturnDate + 14 days
  actionNeeded,

  /// Outstanding == 0
  fulfilled,
}

/// Constants shared across all stage calculations.
const int _kOverdueDays = 14;
const int _kBlacklistDays = 20;

/// Calculates the [DistributionStage] for [d] given [now].
///
/// Uses **date-only** arithmetic (time component stripped) so that a
/// distribution due on day 14 is correctly classified as [actionNeeded]
/// regardless of what time of day it is.
DistributionStage calcStage(DistributionEntity d, DateTime now) {
  // Strip time — compare calendar days only.
  final today = DateTime(now.year, now.month, now.day);
  final dueDay = DateTime(
    d.expectedYieldDueDate.year,
    d.expectedYieldDueDate.month,
    d.expectedYieldDueDate.day,
  );

  if (d.outstandingQuantity <= 0) return DistributionStage.fulfilled;
  if (today.isBefore(dueDay)) return DistributionStage.pending;

  final daysSinceDue = today.difference(dueDay).inDays;
  if (daysSinceDue >= _kOverdueDays) return DistributionStage.actionNeeded;
  return DistributionStage.reminder;
}

/// Returns true when the distribution's farmer should be auto-blacklisted.
/// Outstanding > 0 AND today >= expectedReturnDate + 20 days.
bool shouldAutoBlacklist(DistributionEntity d, DateTime now) {
  if (d.outstandingQuantity <= 0) return false;
  final today = DateTime(now.year, now.month, now.day);
  final dueDay = DateTime(
    d.expectedYieldDueDate.year,
    d.expectedYieldDueDate.month,
    d.expectedYieldDueDate.day,
  );
  return today.difference(dueDay).inDays >= _kBlacklistDays;
}

/// Logs every distribution's calculated stage to the debug console.
///
/// Prints in the format requested for Step 1 diagnosis:
///   Farmer Name, Expected Return Date, Today, Outstanding Qty,
///   whether it is Reminder, whether it is Overdue (Action Needed).
///
/// This is TEMPORARY — removed after diagnosis is complete.
void debugLogStages({
  required List<DistributionEntity> distributions,
  required DateTime now,
  required String Function(String farmerId) farmerName,
}) {
  if (!kDebugMode) return;

  final today = DateTime(now.year, now.month, now.day);
  debugPrint('──── Distribution Stage Debug [Today: ${today.toString().substring(0, 10)}] ────');
  debugPrint('Total distributions loaded: ${distributions.length}');

  for (final d in distributions) {
    final stage = calcStage(d, now);
    final isReminder    = stage == DistributionStage.reminder;
    final isActionNeeded = stage == DistributionStage.actionNeeded;
    final blacklist = shouldAutoBlacklist(d, now);

    debugPrint(
      '\nFarmer:\n${farmerName(d.farmerId)}\n\n'
      'Distribution Date:\n${d.distributionDate.toLocal().toString().substring(0, 10)}\n\n'
      'Expected Return:\n${d.expectedYieldDueDate.toLocal().toString().substring(0, 10)}\n\n'
      'Today:\n${today.toString().substring(0, 10)}\n\n'
      'Outstanding:\n${d.outstandingQuantity}\n\n'
      'Reminder:\n$isReminder\n\n'
      'Overdue (Action Needed):\n$isActionNeeded'
      '${blacklist ? "\n\nAUTO-BLACKLIST: true" : ""}',
    );
  }

  debugPrint('\n────────────────────────────────────────────');
}
