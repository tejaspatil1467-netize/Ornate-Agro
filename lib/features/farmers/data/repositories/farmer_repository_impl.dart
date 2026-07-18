import 'package:flutter/foundation.dart' show debugPrint;
import '../../../../shared/domain/entities/farmer_entity.dart';
import '../../domain/repositories/farmer_repository.dart';
import '../datasources/farmer_local_datasource.dart';

/// Implementation of FarmerRepository
class FarmerRepositoryImpl implements FarmerRepository {
  FarmerRepositoryImpl(this._localDataSource);

  final FarmerLocalDataSource _localDataSource;

  @override
  Future<List<FarmerEntity>> getAllFarmers() async {
    return _localDataSource.getAllFarmers();
  }

  @override
  Future<FarmerEntity?> getFarmerById(String id) async {
    return _localDataSource.getFarmerById(id);
  }

  @override
  Future<List<FarmerEntity>> searchFarmers(String query) async {
    if (query.trim().isEmpty) {
      return getAllFarmers();
    }
    return _localDataSource.searchFarmers(query.trim());
  }

  static String _normalizeContact(String c) => c.replaceAll(RegExp(r'\D'), '');

  @override
  Future<FarmerEntity> createFarmer(FarmerEntity farmer) async {
    final contact = _normalizeContact(farmer.contactNumber).isNotEmpty
        ? _normalizeContact(farmer.contactNumber)
        : farmer.contactNumber;
    debugPrint('[Repo][Stage-4c-1] createFarmer: name="${farmer.fullName}", contact="$contact"');
    final exists = await _localDataSource.farmerExists(farmer.fullName, contact);
    debugPrint('[Repo][Stage-4c-2] farmerExists="$exists"');
    if (exists) {
      debugPrint('[Repo][Stage-4c-2] ❌ DuplicateFarmerException thrown — farmer already exists');
      throw DuplicateFarmerException();
    }

    final nextId = await _localDataSource.generateNextFarmerId();
    debugPrint('[Repo][Stage-4c-3] Generated ID: $nextId');

    // Set timestamps and generated ID
    final farmerWithTimestamps = FarmerEntity(
      id: nextId,
      fullName: farmer.fullName,
      contactNumber: farmer.contactNumber,
      village: farmer.village,
      plotCount: farmer.plotCount,
      areaPerPlot: farmer.areaPerPlot,
      assignedCropTypeId: farmer.assignedCropTypeId,
      classification: farmer.classification,
      lastContactAt: farmer.lastContactAt,
      createdAt: DateTime.now(),
      updatedAt: null,
    );

    debugPrint('[Repo][Stage-4c-4] Calling insertFarmer with id=$nextId...');
    await _localDataSource.insertFarmer(farmerWithTimestamps);
    debugPrint('[Repo][Stage-4c-4] ✅ insertFarmer returned successfully → Firestore write done');
    return farmerWithTimestamps;
  }

  @override
  Future<FarmerEntity> updateFarmer(FarmerEntity farmer) async {
    // Check if farmer exists
    final existing = await _localDataSource.getFarmerById(farmer.id);
    if (existing == null) {
      throw FarmerNotFoundException(farmer.id);
    }

    final contact = _normalizeContact(farmer.contactNumber).isNotEmpty
        ? _normalizeContact(farmer.contactNumber)
        : farmer.contactNumber;
    final exists = await _localDataSource.farmerExistsExcludingId(
      farmer.fullName,
      contact,
      farmer.id,
    );
    if (exists) {
      throw DuplicateFarmerException();
    }

    // Update with timestamp
    final updatedFarmer = FarmerEntity(
      id: farmer.id,
      fullName: farmer.fullName,
      contactNumber: farmer.contactNumber,
      village: farmer.village,
      plotCount: farmer.plotCount,
      areaPerPlot: farmer.areaPerPlot,
      assignedCropTypeId: farmer.assignedCropTypeId,
      classification: farmer.classification,
      lastContactAt: farmer.lastContactAt,
      createdAt: existing.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await _localDataSource.updateFarmer(updatedFarmer);
    return updatedFarmer;
  }

  @override
  Future<void> deleteFarmer(String id) async {
    final exists = await _localDataSource.getFarmerById(id);
    if (exists == null) {
      throw FarmerNotFoundException(id);
    }
    await _localDataSource.deleteFarmer(id);
  }

  @override
  Future<bool> farmerExists(String fullName, String contactNumber) async {
    return _localDataSource.farmerExists(fullName, contactNumber);
  }

  @override
  Future<List<FarmerEntity>> getFarmersByClassification(FarmerClassification classification) async {
    return _localDataSource.getFarmersByClassification(classification);
  }

  @override
  Future<List<FarmerEntity>> getFarmersByVillage(String village) async {
    return _localDataSource.getFarmersByVillage(village);
  }

  @override
  Future<FarmerEntity?> getFarmerByContact(String normalizedMobile) async {
    return _localDataSource.getFarmerByContact(normalizedMobile);
  }
}
