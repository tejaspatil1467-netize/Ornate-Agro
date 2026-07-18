import 'package:equatable/equatable.dart';

/// Why a distribution was blocked from being auto-created on import.
enum ApprovalBlockReason { blacklisted, outstanding, both }

/// Lifecycle of an import approval request.
enum ApprovalStatus { pending, approved, rejected }

/// A distribution request that was blocked during Excel import and
/// requires Authority approval before being created.
class PendingApprovalEntity extends Equatable {
  const PendingApprovalEntity({
    required this.id,
    required this.farmerId,
    required this.farmerName,
    required this.mobile,
    required this.village,
    required this.cropTypeName,
    required this.quantity,
    required this.blockReason,
    required this.createdAt,
    this.status = ApprovalStatus.pending,
  });

  final String id;
  final String farmerId;
  final String farmerName;
  final String mobile;
  final String village;
  final String cropTypeName;
  final double quantity;
  final ApprovalBlockReason blockReason;
  final ApprovalStatus status;
  final DateTime createdAt;

  PendingApprovalEntity copyWith({
    String? id,
    String? farmerId,
    String? farmerName,
    String? mobile,
    String? village,
    String? cropTypeName,
    double? quantity,
    ApprovalBlockReason? blockReason,
    ApprovalStatus? status,
    DateTime? createdAt,
  }) {
    return PendingApprovalEntity(
      id: id ?? this.id,
      farmerId: farmerId ?? this.farmerId,
      farmerName: farmerName ?? this.farmerName,
      mobile: mobile ?? this.mobile,
      village: village ?? this.village,
      cropTypeName: cropTypeName ?? this.cropTypeName,
      quantity: quantity ?? this.quantity,
      blockReason: blockReason ?? this.blockReason,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props =>
      [id, farmerId, cropTypeName, quantity, blockReason, status];
}
