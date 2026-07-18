/// Represents one fully parsed and validated row from an import file.
class ImportRow {
  const ImportRow({
    required this.farmerName,
    required this.mobile,
    required this.village,
    required this.cropTypeName,
    required this.quantity,
  });

  final String farmerName;
  final String mobile; // normalized digits only
  final String village;
  final String cropTypeName;
  final double quantity;
}

/// Aggregated result returned to the UI after processing an import file.
class ImportSummary {
  ImportSummary()
      : farmersCreated = 0,
        farmersFound = 0,
        distributionsCreated = 0,
        rowsSkipped = 0,
        errors = [];

  int farmersCreated;
  int farmersFound;
  int distributionsCreated;
  int rowsSkipped;
  /// Per-row human-readable validation / processing errors.
  List<String> errors;

  int get totalRows => farmersCreated + farmersFound + rowsSkipped;

  @override
  String toString() => 'ImportSummary('
      'farmersCreated=$farmersCreated, '
      'farmersFound=$farmersFound, '
      'distributionsCreated=$distributionsCreated, '
      'rowsSkipped=$rowsSkipped, '
      'errors=${errors.length})';
}
