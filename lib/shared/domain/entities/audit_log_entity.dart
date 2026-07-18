import 'package:equatable/equatable.dart';
import 'pending_approval_entity.dart';

/// Whether the authority approved or rejected the distribution.
enum AuditAction { approved, rejected }

/// Immutable audit record written whenever an authority approves or rejects
/// a pending import distribution. Never deleted from Firestore.
class AuditLogEntity extends Equatable {
  const AuditLogEntity({
    required this.id,
    required this.pendingApprovalId,
    required this.farmerId,
    required this.farmerName,
    required this.cropTypeName,
    required this.quantity,
    required this.blockReason,
    required this.action,
    required this.authorityUserId,
    required this.authorityUsername,
    required this.timestamp,
    this.rejectionReason,
    this.distributionId,
  });

  final String id;
  final String pendingApprovalId;
  final String farmerId;
  final String farmerName;
  final String cropTypeName;
  final double quantity;
  final ApprovalBlockReason blockReason;
  final AuditAction action;
  final String authorityUserId;
  final String authorityUsername;
  final DateTime timestamp;
  /// Only set when action == rejected
  final String? rejectionReason;
  /// Only set when action == approved — the created distribution's ID
  final String? distributionId;

  @override
  List<Object?> get props => [id, action, farmerId, timestamp];
}
