import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';

/// Firestore data source for distributions.
class DistributionLocalDataSource {
  DistributionLocalDataSource(this._firestore);

  final FirebaseFirestore _firestore;

  static const String _collectionName = 'distributions';

  // ── Date parsing helper ─────────────────────────────────────────────────
  //
  // Firestore returns date fields as:
  //   • Timestamp  — when written via Timestamp.fromMillisecondsSinceEpoch
  //   • int        — when written as millisecondsSinceEpoch directly
  //   • String     — edge case from older manual imports
  //   • null       — missing field
  //
  // The previous `as int` cast threw TypeError for Timestamp values,
  // silently causing getAllDistributions() to throw and the BLoC to emit
  // failure with distributions=null — making every count show 0.
  DateTime? _toDateTime(dynamic value, {bool required = false}) {
    if (value == null) {
      return required ? DateTime(1970) : null;
    }
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
      final ms = int.tryParse(value);
      if (ms != null) return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    debugPrint('[DistDS] _toDateTime: unrecognised type ${value.runtimeType} value=$value');
    return required ? DateTime(1970) : null;
  }

  /// Convert a Firestore document map to [DistributionEntity].
  DistributionEntity _mapToEntity(Map<String, dynamic> map) {
    final distDate   = _toDateTime(map['distribution_date'],       required: true)!;
    final dueDate    = _toDateTime(map['expected_yield_due_date'], required: true)!;
    final returnDate = _toDateTime(map['actual_return_date']);
    final createdAt  = _toDateTime(map['created_at']) ?? DateTime.now();
    final updatedAt  = _toDateTime(map['updated_at']);

    // ── DEBUG LOG (Step 1): trace each distribution as it is mapped ─────────
    debugPrint(
      '[DistDS] Mapping distribution id=${map["id"]} '
      'farmer=${map["farmer_id"]} '
      'expectedReturn=${dueDate.toLocal().toString().substring(0, 10)} '
      'outstanding=${((map["quantity_distributed"] as num?)?.toDouble() ?? 0) - ((map["quantity_returned"] as num?)?.toDouble() ?? 0)} '
      'raw_due=${map["expected_yield_due_date"]?.runtimeType}',
    );

    return DistributionEntity(
      id: map['id'] as String,
      farmerId: map['farmer_id'] as String,
      seedType: map['seed_type'] as String,
      quantityDistributed: (map['quantity_distributed'] as num).toDouble(),
      distributionDate: distDate,
      expectedYieldDueDate: dueDate,
      recordedByStaffId: map['recorded_by_staff_id'] as String,
      status: DistributionStatus.values.firstWhere(
        (s) => s.name == (map['status'] as String? ?? 'pending'),
        orElse: () => DistributionStatus.pending,
      ),
      quantityReturned: (map['quantity_returned'] as num?)?.toDouble() ?? 0,
      actualReturnDate: returnDate,
      amendmentReason: map['amendment_reason'] as String?,
      amendedByAuthorityId: map['amended_by_authority_id'] as String?,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Convert a [DistributionEntity] to a DB map.
  Map<String, dynamic> _entityToMap(DistributionEntity entity) {
    return {
      'id': entity.id,
      'farmer_id': entity.farmerId,
      'seed_type': entity.seedType,
      'quantity_distributed': entity.quantityDistributed,
      'distribution_date': entity.distributionDate.millisecondsSinceEpoch,
      'expected_yield_due_date':
          entity.expectedYieldDueDate.millisecondsSinceEpoch,
      'recorded_by_staff_id': entity.recordedByStaffId,
      'status': entity.status.name,
      'quantity_returned': entity.quantityReturned,
      'actual_return_date': entity.actualReturnDate?.millisecondsSinceEpoch,
      'amendment_reason': entity.amendmentReason,
      'amended_by_authority_id': entity.amendedByAuthorityId,
      'created_at': entity.createdAt?.millisecondsSinceEpoch ??
          DateTime.now().millisecondsSinceEpoch,
      'updated_at': entity.updatedAt?.millisecondsSinceEpoch,
    };
  }

  /// Get all distributions ordered by date descending.
  Future<List<DistributionEntity>> getAllDistributions() async {
    final snapshot = await _firestore.collection(_collectionName).get();
    final list = snapshot.docs.map((doc) => _mapToEntity(doc.data())).toList();
    list.sort((a, b) => b.distributionDate.compareTo(a.distributionDate));
    return list;
  }

  /// Get a distribution by ID.
  Future<DistributionEntity?> getDistributionById(String id) async {
    final doc = await _firestore.collection(_collectionName).doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return _mapToEntity(doc.data()!);
  }

  /// Get all distributions for a specific farmer.
  Future<List<DistributionEntity>> getDistributionsByFarmer(
      String farmerId) async {
    final snapshot = await _firestore
        .collection(_collectionName)
        .where('farmer_id', isEqualTo: farmerId)
        .get();
    final list = snapshot.docs.map((doc) => _mapToEntity(doc.data())).toList();
    list.sort((a, b) => b.distributionDate.compareTo(a.distributionDate));
    return list;
  }

  /// Insert a new distribution record.
  Future<void> insertDistribution(DistributionEntity entity) async {
    final map = _entityToMap(entity);
    map['created_at'] = DateTime.now().millisecondsSinceEpoch;
    await _firestore.collection(_collectionName).doc(entity.id).set(map);
  }

  /// Update an existing distribution (amendment only, no delete).
  Future<void> updateDistribution(DistributionEntity entity) async {
    final map = _entityToMap(entity);
    map['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    await _firestore.collection(_collectionName).doc(entity.id).update(map);
  }

  /// Get distributions matching filters.
  Future<List<DistributionEntity>> getFilteredDistributions({
    DateTime? startDate,
    DateTime? endDate,
    String? seedType,
    String? farmerId,
    DistributionStatus? status,
  }) async {
    final all = await getAllDistributions();

    return all.where((d) {
      if (startDate != null && d.distributionDate.isBefore(startDate)) {
        return false;
      }
      if (endDate != null && d.distributionDate.isAfter(endDate)) {
        return false;
      }
      if (seedType != null && seedType.isNotEmpty && d.seedType != seedType) {
        return false;
      }
      if (farmerId != null && farmerId.isNotEmpty && d.farmerId != farmerId) {
        return false;
      }
      if (status != null && d.status != status) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Fetches distributions within [start, end] using a single Firestore
  /// date-range query — avoids downloading the full collection.
  /// Optionally filters by [seedType] in-memory after the fetch.
  Future<List<DistributionEntity>> getDistributionsForDateRange({
    required DateTime start,
    required DateTime end,
    String? seedType,
  }) async {
    final snapshot = await _firestore
        .collection(_collectionName)
        .where('distribution_date',
            isGreaterThanOrEqualTo: start.millisecondsSinceEpoch)
        .where('distribution_date',
            isLessThanOrEqualTo: end.millisecondsSinceEpoch)
        .get();

    List<DistributionEntity> list =
        snapshot.docs.map((doc) => _mapToEntity(doc.data())).toList();

    if (seedType != null && seedType.isNotEmpty) {
      list = list.where((d) => d.seedType == seedType).toList();
    }

    list.sort((a, b) => a.distributionDate.compareTo(b.distributionDate));
    return list;
  }
}
