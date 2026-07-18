import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../../../../shared/domain/entities/pending_approval_entity.dart';
import '../../../../shared/domain/entities/audit_log_entity.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';
import '../../../../features/distribution/data/datasources/distribution_local_datasource.dart';
import '../../../../features/crop_config/data/datasources/crop_type_local_datasource.dart';
import '../../../../core/utils/id_generator.dart';

/// Firestore datasource for the import approval workflow.
///
/// Collections:
///   - `import_approvals`  — pending / approved / rejected entries
///   - `import_audit_log`  — immutable audit trail (never deleted)
class ImportApprovalDataSource {
  ImportApprovalDataSource(this._firestore);

  final FirebaseFirestore _firestore;
  static const _approvalsColl = 'import_approvals';
  static const _auditColl = 'import_audit_log';

  // ---------------------------------------------------------------------------
  // Mapping helpers
  // ---------------------------------------------------------------------------

  PendingApprovalEntity _mapToApproval(Map<String, dynamic> d) {
    return PendingApprovalEntity(
      id: d['id'] as String,
      farmerId: d['farmer_id'] as String,
      farmerName: d['farmer_name'] as String,
      mobile: d['mobile'] as String,
      village: d['village'] as String? ?? '',
      cropTypeName: d['crop_type_name'] as String,
      quantity: (d['quantity'] as num).toDouble(),
      blockReason: ApprovalBlockReason.values.firstWhere(
          (r) => r.name == d['block_reason'],
          orElse: () => ApprovalBlockReason.outstanding),
      status: ApprovalStatus.values.firstWhere(
          (s) => s.name == d['status'],
          orElse: () => ApprovalStatus.pending),
      createdAt: DateTime.fromMillisecondsSinceEpoch(d['created_at'] as int),
    );
  }

  Map<String, dynamic> _approvalToMap(PendingApprovalEntity e) => {
        'id': e.id,
        'farmer_id': e.farmerId,
        'farmer_name': e.farmerName,
        'mobile': e.mobile,
        'village': e.village,
        'crop_type_name': e.cropTypeName,
        'quantity': e.quantity,
        'block_reason': e.blockReason.name,
        'status': e.status.name,
        'created_at': e.createdAt.millisecondsSinceEpoch,
      };

  Map<String, dynamic> _auditToMap(AuditLogEntity e) => {
        'id': e.id,
        'pending_approval_id': e.pendingApprovalId,
        'farmer_id': e.farmerId,
        'farmer_name': e.farmerName,
        'crop_type_name': e.cropTypeName,
        'quantity': e.quantity,
        'block_reason': e.blockReason.name,
        'action': e.action.name,
        'authority_user_id': e.authorityUserId,
        'authority_username': e.authorityUsername,
        'timestamp': e.timestamp.millisecondsSinceEpoch,
        'rejection_reason': e.rejectionReason,
        'distribution_id': e.distributionId,
      };

  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  Future<void> insertPendingApproval(PendingApprovalEntity entity) async {
    await _firestore
        .collection(_approvalsColl)
        .doc(entity.id)
        .set(_approvalToMap(entity));
  }

  /// Returns all approvals with status == pending, ordered by creation time.
  Future<List<PendingApprovalEntity>> getPendingApprovals() async {
    final snap = await _firestore
        .collection(_approvalsColl)
        .where('status', isEqualTo: ApprovalStatus.pending.name)
        .orderBy('created_at')
        .get();
    return snap.docs.map((d) => _mapToApproval(d.data())).toList();
  }

  /// Returns ALL approvals (for history view).
  Future<List<PendingApprovalEntity>> getAllApprovals() async {
    final snap = await _firestore
        .collection(_approvalsColl)
        .orderBy('created_at', descending: true)
        .get();
    return snap.docs.map((d) => _mapToApproval(d.data())).toList();
  }

  /// Approve: create the distribution, mark approval as approved, write audit.
  Future<String> approveEntry({
    required PendingApprovalEntity entry,
    required DistributionLocalDataSource distributionDs,
    required CropTypeLocalDataSource cropTypeDs,
    required String authorityUserId,
    required String authorityUsername,
  }) async {
    // Resolve crop type for growing period
    final cropType = await cropTypeDs.getCropTypeByName(entry.cropTypeName);
    if (cropType == null) {
      throw Exception('Crop type "${entry.cropTypeName}" not found.');
    }

    final now = DateTime.now();
    final dstId = generateId(prefix: 'DST');
    final distribution = DistributionEntity(
      id: dstId,
      farmerId: entry.farmerId,
      seedType: cropType.name,
      quantityDistributed: entry.quantity,
      distributionDate: now,
      expectedYieldDueDate: now.add(Duration(days: cropType.growingPeriodDays)),
      recordedByStaffId: authorityUserId,
      status: DistributionStatus.pending,
    );

    await distributionDs.insertDistribution(distribution);

    // Mark approval as approved
    await _firestore
        .collection(_approvalsColl)
        .doc(entry.id)
        .update({'status': ApprovalStatus.approved.name});

    // Write immutable audit log
    final auditId = const Uuid().v4();
    final audit = AuditLogEntity(
      id: auditId,
      pendingApprovalId: entry.id,
      farmerId: entry.farmerId,
      farmerName: entry.farmerName,
      cropTypeName: entry.cropTypeName,
      quantity: entry.quantity,
      blockReason: entry.blockReason,
      action: AuditAction.approved,
      authorityUserId: authorityUserId,
      authorityUsername: authorityUsername,
      timestamp: now,
      distributionId: dstId,
    );
    await _firestore
        .collection(_auditColl)
        .doc(auditId)
        .set(_auditToMap(audit));

    return dstId;
  }

  /// Reject: mark approval as rejected, write audit. No distribution created.
  Future<void> rejectEntry({
    required PendingApprovalEntity entry,
    required String rejectionReason,
    required String authorityUserId,
    required String authorityUsername,
  }) async {
    final now = DateTime.now();

    await _firestore
        .collection(_approvalsColl)
        .doc(entry.id)
        .update({'status': ApprovalStatus.rejected.name});

    final auditId = const Uuid().v4();
    final audit = AuditLogEntity(
      id: auditId,
      pendingApprovalId: entry.id,
      farmerId: entry.farmerId,
      farmerName: entry.farmerName,
      cropTypeName: entry.cropTypeName,
      quantity: entry.quantity,
      blockReason: entry.blockReason,
      action: AuditAction.rejected,
      authorityUserId: authorityUserId,
      authorityUsername: authorityUsername,
      timestamp: now,
      rejectionReason: rejectionReason,
    );
    await _firestore
        .collection(_auditColl)
        .doc(auditId)
        .set(_auditToMap(audit));
  }
}
