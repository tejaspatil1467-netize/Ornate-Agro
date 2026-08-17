import '../../shared/domain/entities/farmer_entity.dart';
import '../../features/distribution/data/datasources/distribution_local_datasource.dart';
import '../../features/farmers/data/datasources/farmer_local_datasource.dart';
import '../constants/app_constants.dart';
import 'demo_clock.dart';

/// Req 5: Automatic farmer classification engine.
///
/// Evaluates a farmer's distributions to compute the correct
/// [FarmerClassification] using dynamic date math and outstanding quantity.
///
/// Classification rules:
/// - **Regular**: no overdue outstanding distributions
/// - **Sleepy**: all yield returned but no contact within escalation window
/// - **Reminder**: yield NOT returned, but within 0–13 days after due date
/// - **Blacklist**: yield NOT returned AND >= 20 days after due date
///
/// NOTE: This service does NOT mutate Firestore distribution status fields.
/// Category is computed on-the-fly from dates and outstandingQuantity.
class ClassificationService {
  ClassificationService({
    required this.distributionDataSource,
    required this.farmerDataSource,
    this.demoClock,
  });

  final DistributionLocalDataSource distributionDataSource;
  final FarmerLocalDataSource farmerDataSource;
  DemoClock? demoClock;

  /// Compute and apply classification for a single farmer.
  /// Returns the new classification.
  Future<FarmerClassification> classifyFarmer(FarmerEntity farmer) async {
    // Blacklisted farmers stay blacklisted (only authority can change).
    if (farmer.classification == FarmerClassification.blacklist) {
      return FarmerClassification.blacklist;
    }

    final distributions =
        await distributionDataSource.getDistributionsByFarmer(farmer.id);

    // No distributions → Regular (nothing to evaluate)
    if (distributions.isEmpty) {
      return FarmerClassification.regular;
    }

    final now = demoClock?.now() ?? DateTime.now();

    // Check if ALL distributions' growing periods have elapsed
    final allPlotsComplete = distributions.every(
      (d) => now.isAfter(d.expectedYieldDueDate) ||
          now.isAtSameMomentAs(d.expectedYieldDueDate),
    );

    if (!allPlotsComplete) {
      // Still within growing period — stay Regular
      return FarmerClassification.regular;
    }

    // Check yield return status purely via outstandingQuantity
    final allYieldReturned = distributions.every(
      (d) => d.outstandingQuantity <= 0,
    );

    if (allYieldReturned) {
      // Yield fully returned — check contact recency
      final bool isInContact = _isInContact(farmer, now);
      return isInContact
          ? FarmerClassification.regular
          : FarmerClassification.sleepy;
    }

    // Yield NOT fully returned — find earliest unfulfilled due date.
    final earliestDueDate = distributions
        .where((d) => d.outstandingQuantity > 0)
        .map((d) => d.expectedYieldDueDate)
        .reduce((a, b) => a.isBefore(b) ? a : b);

    final daysSinceDue = now.difference(earliestDueDate).inDays;

    // Auto-blacklist: >= 20 days past due with outstanding quantity.
    if (daysSinceDue >= AppConstants.blacklistThresholdDays) {
      return FarmerClassification.blacklist;
    }

    // Reminder: 0–19 days past due date with outstanding quantity.
    return FarmerClassification.reminder;
  }

  /// Check if farmer has had contact within the escalation window.
  bool _isInContact(FarmerEntity farmer, DateTime now) {
    if (farmer.lastContactAt == null) return false;
    final daysSinceContact = now.difference(farmer.lastContactAt!).inDays;
    return daysSinceContact <= AppConstants.contactEscalationDays;
  }

  /// Evaluate and update classification for a single farmer.
  /// Returns true if classification changed.
  Future<bool> evaluateAndUpdate(FarmerEntity farmer) async {
    final newClassification = await classifyFarmer(farmer);

    if (newClassification != farmer.classification) {
      final updated = FarmerEntity(
        id: farmer.id,
        fullName: farmer.fullName,
        contactNumber: farmer.contactNumber,
        village: farmer.village,
        plotCount: farmer.plotCount,
        areaPerPlot: farmer.areaPerPlot,
        assignedCropTypeId: farmer.assignedCropTypeId,
        classification: newClassification,
        lastContactAt: farmer.lastContactAt,
        createdAt: farmer.createdAt,
        updatedAt: DateTime.now(),
      );
      await farmerDataSource.updateFarmer(updated);
      return true;
    }
    return false;
  }

  /// Evaluate and update classification for ALL farmers.
  /// Returns count of farmers whose classification changed.
  Future<int> evaluateAllFarmers() async {
    final farmers = await farmerDataSource.getAllFarmers();
    int changedCount = 0;
    for (final farmer in farmers) {
      final changed = await evaluateAndUpdate(farmer);
      if (changed) changedCount++;
    }
    return changedCount;
  }
}
