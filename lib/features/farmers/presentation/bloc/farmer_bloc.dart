import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../../shared/domain/entities/farmer_entity.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';
import '../../domain/repositories/farmer_repository.dart';
import '../../domain/models/import_row.dart';
import '../../data/services/excel_import_service.dart';
import '../../../distribution/domain/repositories/distribution_repository.dart';
import '../../../crop_config/data/datasources/crop_type_local_datasource.dart';
import '../../../../core/utils/id_generator.dart';

part 'farmer_state.dart';
part 'farmer_event.dart';

class FarmerBloc extends Bloc<FarmerEvent, FarmerState> {
  FarmerBloc(
    this._farmerRepository, {
    DistributionRepository? distributionRepository,
    CropTypeLocalDataSource? cropTypeDataSource,
  })  : _distributionRepository = distributionRepository,
        _cropTypeDataSource = cropTypeDataSource,
        super(const FarmerState.initial()) {
    on<FarmerLoadRequested>(_onLoadRequested);
    on<FarmerSearchRequested>(_onSearchRequested);
    on<FarmerCreateRequested>(_onCreateRequested);
    on<FarmerUpdateRequested>(_onUpdateRequested);
    on<FarmerDeleteRequested>(_onDeleteRequested);
    on<FarmerLoadByIdRequested>(_onLoadByIdRequested);
    on<FarmerFilterByClassificationRequested>(_onFilterByClassification);
    on<FarmerFilterByVillageRequested>(_onFilterByVillage);
    on<FarmerCreateMultipleRequested>(_onCreateMultipleRequested);
    on<FarmerImportWithDistributionsRequested>(_onImportWithDistributions);

    // Load farmers on initialization
    add(const FarmerLoadRequested());
  }

  final FarmerRepository _farmerRepository;
  final DistributionRepository? _distributionRepository;
  final CropTypeLocalDataSource? _cropTypeDataSource;
  final _importService = ExcelImportService();

  void _onLoadRequested(
      FarmerLoadRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      final farmers = await _farmerRepository.getAllFarmers();
      emit(FarmerState.loaded(farmers));
    } catch (e) {
      emit(FarmerState.failure('Failed to load farmers: ${e.toString()}'));
    }
  }

  void _onSearchRequested(
      FarmerSearchRequested event, Emitter<FarmerState> emit) async {
    if (event.query.isEmpty) {
      add(const FarmerLoadRequested());
      return;
    }
    emit(const FarmerState.loading());
    try {
      final farmers = await _farmerRepository.searchFarmers(event.query);
      emit(FarmerState.loaded(farmers));
    } catch (e) {
      emit(FarmerState.failure('Search failed: ${e.toString()}'));
    }
  }

  void _onCreateRequested(
      FarmerCreateRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      await _farmerRepository.createFarmer(event.farmer);
      add(const FarmerLoadRequested());
      emit(const FarmerState.success('Farmer created successfully'));
    } on DuplicateFarmerException {
      emit(const FarmerState.failure(
          'Farmer with same name and contact already exists'));
    } catch (e) {
      emit(FarmerState.failure('Failed to create farmer: ${e.toString()}'));
    }
  }

  void _onUpdateRequested(
      FarmerUpdateRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      await _farmerRepository.updateFarmer(event.farmer);
      add(const FarmerLoadRequested());
      emit(const FarmerState.success('Farmer updated successfully'));
    } on FarmerNotFoundException {
      emit(const FarmerState.failure('Farmer not found'));
    } on DuplicateFarmerException {
      emit(const FarmerState.failure(
          'Farmer with same name and contact already exists'));
    } catch (e) {
      emit(FarmerState.failure('Failed to update farmer: ${e.toString()}'));
    }
  }

  void _onDeleteRequested(
      FarmerDeleteRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      await _farmerRepository.deleteFarmer(event.id);
      add(const FarmerLoadRequested());
      emit(const FarmerState.success('Farmer deleted successfully'));
    } on FarmerNotFoundException {
      emit(const FarmerState.failure('Farmer not found'));
    } catch (e) {
      emit(FarmerState.failure('Failed to delete farmer: ${e.toString()}'));
    }
  }

  void _onLoadByIdRequested(
      FarmerLoadByIdRequested event, Emitter<FarmerState> emit) async {
    try {
      final farmer = await _farmerRepository.getFarmerById(event.id);
      if (farmer == null) {
        emit(const FarmerState.failure('Farmer not found'));
      } else {
        emit(FarmerState.farmerLoaded(farmer));
      }
    } catch (e) {
      emit(FarmerState.failure('Failed to load farmer: ${e.toString()}'));
    }
  }

  void _onFilterByClassification(
      FarmerFilterByClassificationRequested event,
      Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      final farmers =
          await _farmerRepository.getFarmersByClassification(event.classification);
      emit(FarmerState.loaded(farmers));
    } catch (e) {
      emit(FarmerState.failure('Failed to filter farmers: ${e.toString()}'));
    }
  }

  void _onFilterByVillage(
      FarmerFilterByVillageRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    try {
      final farmers = await _farmerRepository.getFarmersByVillage(event.village);
      emit(FarmerState.loaded(farmers));
    } catch (e) {
      emit(FarmerState.failure('Failed to filter farmers: ${e.toString()}'));
    }
  }

  void _onCreateMultipleRequested(
      FarmerCreateMultipleRequested event, Emitter<FarmerState> emit) async {
    emit(const FarmerState.loading());
    int successCount = 0;
    int duplicateCount = 0;
    int errorCount = 0;

    for (final farmer in event.farmers) {
      try {
        await _farmerRepository.createFarmer(farmer);
        successCount++;
      } on DuplicateFarmerException {
        duplicateCount++;
      } catch (e) {
        errorCount++;
      }
    }

    add(const FarmerLoadRequested());
    final msgParts = <String>[];
    if (successCount > 0) msgParts.add('Imported $successCount');
    if (duplicateCount > 0) msgParts.add('Skipped $duplicateCount duplicates');
    if (errorCount > 0) msgParts.add('Failed $errorCount');

    final message =
        msgParts.isEmpty ? 'No farmers imported' : msgParts.join(', ');
    emit(FarmerState.success(message));
  }

  // ---------------------------------------------------------------------------
  // New: header-mapped import with automatic distribution creation
  // ---------------------------------------------------------------------------
  Future<void> _onImportWithDistributions(
      FarmerImportWithDistributionsRequested event,
      Emitter<FarmerState> emit) async {
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    debugPrint('[Bloc][Stage-2] ✅ _onImportWithDistributions ENTERED');
    debugPrint('[Bloc][Stage-2]    ext=${event.fileExtension}, bytes=${event.fileBytes.length}');
    debugPrint('[Bloc][Stage-2]    distributionRepository=${_distributionRepository != null ? "PRESENT" : "NULL ❌"}');
    debugPrint('[Bloc][Stage-2]    cropTypeDataSource=${_cropTypeDataSource != null ? "PRESENT" : "NULL ❌"}');

    emit(const FarmerState.loading());

    final summary = ImportSummary();

    // ── Stage 3: Parse file bytes ──────────────────────────────────────────
    debugPrint('[Bloc][Stage-3] Calling ExcelImportService.parse()...');
    final parsed = _importService.parse(event.fileBytes, event.fileExtension);
    debugPrint('[Bloc][Stage-3] ✅ Parse complete:');
    debugPrint('[Bloc][Stage-3]    validRows=${parsed.rows.length}');
    debugPrint('[Bloc][Stage-3]    rowsSkipped=${parsed.rowsSkipped}');
    debugPrint('[Bloc][Stage-3]    errors(${parsed.errors.length}): ${parsed.errors}');

    summary.rowsSkipped += parsed.rowsSkipped;
    summary.errors.addAll(parsed.errors);

    if (parsed.rows.isEmpty) {
      debugPrint('[Bloc][Stage-3] ⚠️  NO VALID ROWS — import will produce nothing. Check errors above.');
    }

    final distRepo = _distributionRepository;
    final cropDs = _cropTypeDataSource;

    // ── Stage 4: Process each row ─────────────────────────────────────────
    for (int i = 0; i < parsed.rows.length; i++) {
      final row = parsed.rows[i];
      debugPrint('─────────────────────────────────────────────────');
      debugPrint('[Bloc][Stage-4][Row $i] Processing: name="${row.farmerName}", mobile="${row.mobile}", village="${row.village}", crop="${row.cropTypeName}", qty=${row.quantity}');

      try {
        // ── Stage 4a: Resolve crop type ──────────────────────────────────
        debugPrint('[Bloc][Stage-4a][Row $i] Looking up crop type "${row.cropTypeName}"...');
        final cropType = cropDs != null
            ? await cropDs.getCropTypeByName(row.cropTypeName)
            : null;

        if (cropDs == null) {
          debugPrint('[Bloc][Stage-4a][Row $i] ❌ SKIP: cropTypeDataSource is NULL — row cannot be processed');
          summary.rowsSkipped++;
          summary.errors.add('Row for ${row.farmerName}: cropTypeDataSource not injected.');
          continue;
        }

        if (cropType == null) {
          debugPrint('[Bloc][Stage-4a][Row $i] ❌ SKIP: Crop type "${row.cropTypeName}" NOT FOUND in Firestore');
          summary.rowsSkipped++;
          summary.errors.add('Row for ${row.farmerName}: Crop type "${row.cropTypeName}" not found in configuration.');
          continue;
        }
        debugPrint('[Bloc][Stage-4a][Row $i] ✅ Crop type found: id=${cropType.id}, name=${cropType.name}, growDays=${cropType.growingPeriodDays}');

        // ── Stage 4b: Find existing farmer ───────────────────────────────
        debugPrint('[Bloc][Stage-4b][Row $i] Looking up farmer by mobile "${row.mobile}"...');
        FarmerEntity farmer;
        final existing = await _farmerRepository.getFarmerByContact(row.mobile);

        if (existing == null) {
          // ── Stage 4c: Create new farmer ─────────────────────────────────
          debugPrint('[Bloc][Stage-4c][Row $i] No existing farmer. Creating new farmer...');
          debugPrint('[Bloc][Stage-4c][Row $i]    fullName="${row.farmerName}", mobile="${row.mobile}", village="${row.village}", cropId=${cropType.id}');
          final created = await _farmerRepository.createFarmer(FarmerEntity(
            id: '', // repo assigns auto-ID
            fullName: row.farmerName,
            contactNumber: row.mobile,
            village: row.village,
            plotCount: 1,
            areaPerPlot: 1.0,
            assignedCropTypeId: cropType.id,
            classification: FarmerClassification.regular,
          ));
          farmer = created;
          debugPrint('[Bloc][Stage-4c][Row $i] ✅ Farmer created in Firestore: id=${farmer.id}, name=${farmer.fullName}');
          summary.farmersCreated++;
        } else {
          debugPrint('[Bloc][Stage-4b][Row $i] ✅ Existing farmer found: id=${existing.id}, name=${existing.fullName}');
          farmer = existing;
          summary.farmersFound++;
        }

        // ── Stage 4d: Create distribution ────────────────────────────────
        if (distRepo != null) {
          final now = DateTime.now();
          final dueDate = now.add(Duration(days: cropType.growingPeriodDays));
          final distId = generateId(prefix: 'DST');
          debugPrint('[Bloc][Stage-4d][Row $i] Creating distribution: id=$distId, farmerId=${farmer.id}, seed=${cropType.name}, qty=${row.quantity}, due=$dueDate');
          await distRepo.createDistribution(DistributionEntity(
            id: distId,
            farmerId: farmer.id,
            seedType: cropType.name,
            quantityDistributed: row.quantity,
            distributionDate: now,
            expectedYieldDueDate: dueDate,
            recordedByStaffId: 'IMPORT',
            status: DistributionStatus.pending,
          ));
          debugPrint('[Bloc][Stage-4d][Row $i] ✅ Distribution created in Firestore: id=$distId');
          summary.distributionsCreated++;
        } else {
          debugPrint('[Bloc][Stage-4d][Row $i] ⚠️  distributionRepository is NULL — distribution NOT created (farmer still saved)');
        }
      } catch (e, st) {
        debugPrint('[Bloc][Stage-4][Row $i] ❌ EXCEPTION: $e');
        debugPrint('[Bloc][Stage-4][Row $i]    StackTrace: $st');
        summary.rowsSkipped++;
        summary.errors.add('Row for ${row.farmerName}: ${e.toString()}');
      }
    }

    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    debugPrint('[Bloc][Stage-5] ✅ Import complete:');
    debugPrint('[Bloc][Stage-5]    farmersCreated=${summary.farmersCreated}');
    debugPrint('[Bloc][Stage-5]    farmersFound=${summary.farmersFound}');
    debugPrint('[Bloc][Stage-5]    distributionsCreated=${summary.distributionsCreated}');
    debugPrint('[Bloc][Stage-5]    rowsSkipped=${summary.rowsSkipped}');
    debugPrint('[Bloc][Stage-5]    errors=${summary.errors}');
    debugPrint('[Bloc][Stage-5] Emitting importDone state...');

    add(const FarmerLoadRequested());
    emit(FarmerState.importDone(summary));

    debugPrint('[Bloc][Stage-5] ✅ importDone state emitted → UI should show summary dialog');
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  }
}
