import '../../../../shared/domain/entities/pending_approval_entity.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';

/// Repository interface for the import approval workflow.
abstract class ImportApprovalRepository {
  /// Save a new pending-approval entry.
  Future<void> createPendingApproval(PendingApprovalEntity entry);

  /// Get all entries currently awaiting review (status == pending).
  Future<List<PendingApprovalEntity>> getPendingApprovals();

  /// Get all entries (pending + approved + rejected) for history.
  Future<List<PendingApprovalEntity>> getAllApprovals();

  /// Approve: creates the distribution and writes audit log.
  /// Returns the generated distribution ID.
  Future<String> approveEntry({
    required PendingApprovalEntity entry,
    required String authorityUserId,
    required String authorityUsername,
  });

  /// Reject: marks as rejected and writes audit log. No distribution created.
  Future<void> rejectEntry({
    required PendingApprovalEntity entry,
    required String rejectionReason,
    required String authorityUserId,
    required String authorityUsername,
  });
}

class ImportApprovalException implements Exception {
  ImportApprovalException(this.message);
  final String message;
  @override
  String toString() => 'ImportApprovalException: $message';
}
