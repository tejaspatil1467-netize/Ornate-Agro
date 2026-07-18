import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/utils/id_generator.dart';
import '../../../../shared/domain/entities/farmer_entity.dart';
import '../bloc/farmer_bloc.dart';
import '../../../crop_config/presentation/bloc/crop_type_bloc.dart';

/// Add/Edit farmer form page
class FarmerFormPage extends StatefulWidget {
  const FarmerFormPage({this.farmer, super.key});

  final FarmerEntity? farmer;

  @override
  State<FarmerFormPage> createState() => _FarmerFormPageState();
}

class _FarmerFormPageState extends State<FarmerFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullNameController;
  late final TextEditingController _contactController;
  late final TextEditingController _villageController;
  late final TextEditingController _plotCountController;
  late final TextEditingController _areaPerPlotController;
  String? _selectedCropTypeId;

  FarmerClassification _selectedClassification = FarmerClassification.regular;
  bool _isLoading = false;

  static const double _maxAreaPerPlot = 9999.99;

  @override
  void initState() {
    super.initState();
    final farmer = widget.farmer;
    _fullNameController = TextEditingController(text: farmer?.fullName ?? '');
    _contactController =
        TextEditingController(text: farmer?.contactNumber ?? '');
    _villageController = TextEditingController(text: farmer?.village ?? '');
    _plotCountController =
        TextEditingController(text: farmer?.plotCount.toString() ?? '');
    _areaPerPlotController =
        TextEditingController(text: farmer?.areaPerPlot.toString() ?? '');
    _selectedCropTypeId = farmer?.assignedCropTypeId;
    _selectedClassification =
        farmer?.classification ?? FarmerClassification.regular;

    // Load available crop types for the dropdown
    context.read<CropTypeBloc>().add(const CropTypeLoadRequested());
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _contactController.dispose();
    _villageController.dispose();
    _plotCountController.dispose();
    _areaPerPlotController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final contact = _contactController.text.replaceAll(RegExp(r'\D'), '');
    final farmer = FarmerEntity(
      id: widget.farmer?.id ?? generateFarmerId(),
      fullName: _fullNameController.text.trim(),
      contactNumber: contact.isEmpty ? _contactController.text.trim() : contact,
      village: _villageController.text.trim(),
      plotCount: int.parse(_plotCountController.text),
      areaPerPlot: double.parse(_areaPerPlotController.text),
      assignedCropTypeId: _selectedCropTypeId ?? '',
      classification: _selectedClassification,
      lastContactAt: widget.farmer?.lastContactAt,
      createdAt: widget.farmer?.createdAt,
      updatedAt: widget.farmer != null ? DateTime.now() : null,
    );

    if (widget.farmer == null) {
      context.read<FarmerBloc>().add(FarmerCreateRequested(farmer));
    } else {
      context.read<FarmerBloc>().add(FarmerUpdateRequested(farmer));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.farmer == null ? 'Add Farmer' : 'Edit Farmer'),
      ),
      body: BlocListener<FarmerBloc, FarmerState>(
        listener: (context, state) {
          if (state.status == FarmerStatus.success) {
            if (state.successMessage != null && mounted) {
               ScaffoldMessenger.of(context).showSnackBar(
                 SnackBar(
                   content: Text(state.successMessage!),
                   backgroundColor: Colors.green,
                   behavior: SnackBarBehavior.floating,
                 ),
               );
            }
            Navigator.pop(context);
          } else if (state.status == FarmerStatus.failure) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.errorMessage ?? 'An error occurred'),
                backgroundColor: Colors.red,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.farmer != null) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Farmer ID',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                    ),
                    subtitle: SelectableText(
                      widget.farmer!.id,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontFamily: 'monospace',
                          ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _fullNameController,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    prefixIcon: Icon(Icons.person),
                    hintText: 'Enter full name',
                  ),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Full name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _contactController,
                  decoration: const InputDecoration(
                    labelText: 'Contact Number *',
                    prefixIcon: Icon(Icons.phone),
                    hintText: '10-12 digits',
                  ),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d\s\-+]')),
                    LengthLimitingTextInputFormatter(14),
                  ],
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Contact number is required';
                    }
                    final digitsOnly = value.replaceAll(RegExp(r'\D'), '');
                    if (digitsOnly.length < 10 || digitsOnly.length > 12) {
                      return 'Enter a valid 10-12 digit contact number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _villageController,
                  decoration: const InputDecoration(
                    labelText: 'Village/Location *',
                    prefixIcon: Icon(Icons.location_on),
                    hintText: 'Village or location name',
                  ),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Village is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _plotCountController,
                        decoration: const InputDecoration(
                          labelText: 'Number of Plots *',
                          prefixIcon: Icon(Icons.agriculture),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Required';
                          }
                          final count = int.tryParse(value);
                          if (count == null || count <= 0) {
                            return 'Enter a positive number';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextFormField(
                        controller: _areaPerPlotController,
                        decoration: const InputDecoration(
                          labelText: 'Area/Plot (acres) *',
                          prefixIcon: Icon(Icons.square_foot),
                          hintText: 'e.g. 2.5',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}')),
                          LengthLimitingTextInputFormatter(8),
                        ],
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Required';
                          }
                          final area = double.tryParse(value);
                          if (area == null || area <= 0) {
                            return 'Enter a positive number';
                          }
                          if (area > _maxAreaPerPlot) {
                            return 'Max $_maxAreaPerPlot acres';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                BlocBuilder<CropTypeBloc, CropTypeState>(
                  builder: (context, cropState) {
                    if (cropState.status == CropTypeBlocStatus.loading) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final cropTypes = cropState.cropTypes ?? [];
                    if (cropTypes.isEmpty) {
                      return const Text(
                          'No crop types configured. Please add them in Crop Config.',
                          style: TextStyle(color: Colors.red));
                    }

                    // Protect against deleted crop types
                    final isValidValue = _selectedCropTypeId != null &&
                        cropTypes.any((c) => c.id == _selectedCropTypeId);
                    final currentValue =
                        isValidValue ? _selectedCropTypeId : null;

                    return DropdownButtonFormField<String>(
                      value: currentValue,
                      decoration: const InputDecoration(
                        labelText: 'Assigned Crop Type *',
                        prefixIcon: Icon(Icons.eco),
                      ),
                      items: cropTypes.map((crop) {
                        return DropdownMenuItem(
                          value: crop.id,
                          child: Text(
                              '${crop.name} (${crop.growingPeriodDays} days)'),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() => _selectedCropTypeId = value);
                      },
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Crop type is required';
                        }
                        return null;
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<FarmerClassification>(
                  value: _selectedClassification,
                  decoration: const InputDecoration(
                    labelText: 'Classification',
                    prefixIcon: Icon(Icons.category),
                  ),
                  items: FarmerClassification.values.map((classification) {
                    return DropdownMenuItem(
                      value: classification,
                      child: Text(classification.name.toUpperCase()),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedClassification = value);
                    }
                  },
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: _isLoading ? null : _handleSubmit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(widget.farmer == null
                          ? 'Create Farmer'
                          : 'Update Farmer'),
                ),
                if (widget.farmer == null) ...[
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text('OR', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _importFromExcel,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Import Multiple via Excel/CSV'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _importFromExcel() async {
    try {
      debugPrint('[Import][Form] Platform: ${kIsWeb ? "Web" : io.Platform.operatingSystem}');

      final result = await FilePicker.platform.pickFiles(
        type: kIsWeb ? FileType.custom : FileType.any,
        allowedExtensions: kIsWeb ? ['xlsx', 'xls', 'csv'] : null,
        allowMultiple: false,
        withData: kIsWeb, // Web: in-memory bytes; native: use file.path
      );

      if (result == null || result.files.isEmpty) {
        debugPrint('[Import][Form] Picker cancelled — no file selected.');
        return;
      }
      if (!mounted) return;

      final file = result.files.first;
      final ext = (file.extension ?? file.name.split('.').last).toLowerCase();
      debugPrint('[Import][Form] File name: ${file.name}, ext: .$ext');

      // Validate extension
      if (ext != 'xlsx' && ext != 'xls' && ext != 'csv') {
        throw Exception(
            'Unsupported format ".$ext". Please select an .xlsx, .xls, or .csv file.');
      }

      // .xls: warn then still attempt parsing
      if (ext == 'xls' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              '.xls has limited support — attempting import. '
              'Convert to .xlsx for best results.'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 4),
        ));
      }

      // ── Platform-specific byte reading ──────────────────────────────────────
      List<int> bytes;
      if (kIsWeb) {
        if (file.bytes == null) {
          throw Exception('No file bytes received from the browser.');
        }
        bytes = file.bytes!;
        debugPrint('[Import][Form][Web] Bytes received: ${bytes.length}');
      } else {
        // Android / iOS / Desktop — read from disk path
        if (file.path == null) {
          throw Exception('File path is null on native platform.');
        }
        final ioFile = io.File(file.path!);
        final exists = await ioFile.exists();
        final fileSize = exists ? await ioFile.length() : 0;

        debugPrint('[Import][Form][Android] Path: ${file.path}');
        debugPrint('[Import][Form][Android] Extension: .$ext');
        debugPrint('[Import][Form][Android] File exists: $exists');
        debugPrint('[Import][Form][Android] File size: $fileSize bytes');

        if (!exists) {
          throw Exception(
              'File not found at: ${file.path}\nPlease try selecting the file again.');
        }
        bytes = await ioFile.readAsBytes();
        debugPrint('[Import][Form][Android] Bytes read: ${bytes.length}');
      }
      // ────────────────────────────────────────────────────────────────────────

      if (!mounted) return;

      // Delegate to the unified import pipeline (same as FarmersListPage)
      context.read<FarmerBloc>().add(
            FarmerImportWithDistributionsRequested(
              fileBytes: bytes,
              fileExtension: ext,
            ),
          );

      // Navigate back so the list page can show the import summary dialog
      Navigator.pop(context);
    } catch (e, st) {
      debugPrint('[Import][Form] FAILED: $e\n$st');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Import failed: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ));
      }
    }
  }
}
