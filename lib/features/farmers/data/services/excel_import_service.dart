import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as excel_pkg;
import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../domain/models/import_row.dart';

/// Parses an Excel (.xlsx/.xls) or CSV file into a list of [ImportRow]s.
///
/// Column mapping is done by **header name** (case- and whitespace-insensitive).
/// Unknown or optional columns like "Sr. No.", "Remarks", "ID" etc. are silently ignored.
///
/// Recognised headers (any order, any casing):
///   Farmer Name  |  Mobile No.  |  Village / Location  |  Crop Type  |  Quantity
class ExcelImportService {
  // ---------------------------------------------------------------------------
  // Header aliases recognised (normalised to lowercase, trimmed)
  // ---------------------------------------------------------------------------
  static const Set<String> _nameKeys = {
    'farmer name', 'name', 'full name', 'farmer'
  };
  static const Set<String> _mobileKeys = {
    'mobile no.', 'mobile no', 'mobile', 'mobile number',
    'contact', 'contact number', 'phone', 'phone no', 'phone no.', 'contact no.'
  };
  static const Set<String> _villageKeys = {
    'village / location', 'village/location', 'village', 'location',
    'village location', 'address'
  };
  static const Set<String> _cropKeys = {
    'crop type', 'crop', 'seed type', 'seed', 'crop name'
  };
  static const Set<String> _quantityKeys = {
    'quantity', 'qty', 'quantity (kg)', 'qty (kg)', 'amount'
  };

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Parse [bytes] from a file with [extension] ('csv', 'xlsx', 'xls').
  /// Returns a [ParseResult] containing valid rows + per-row error messages.
  ParseResult parse(List<int> bytes, String extension) {
    debugPrint('[ExcelImport] parse() ➔ extension=$extension, bytes=${bytes.length}');
    if (extension == 'csv') {
      debugPrint('[ExcelImport] Routing to CSV parser.');
      return _parseCsv(bytes);
    }
    debugPrint('[ExcelImport] Routing to Excel parser.');
    return _parseExcel(bytes);
  }

  // ---------------------------------------------------------------------------
  // Excel parsing
  // ---------------------------------------------------------------------------
  ParseResult _parseExcel(List<int> bytes) {
    final List<ImportRow> rows = [];
    final List<String> errors = [];
    int rowsSkipped = 0;

    excel_pkg.Excel workbook;
    try {
      final Uint8List safeBytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

      // ── DIAGNOSTIC: print first 8 bytes as hex to confirm valid ZIP/xlsx magic ──
      final hexDump = safeBytes.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      debugPrint('[ExcelImport] First 8 bytes (hex): $hexDump');
      // A valid .xlsx (ZIP) ALWAYS starts with: 50 4b 03 04
      // If you see anything else, the file bytes are NOT a valid xlsx.
      final isValidZip = safeBytes.length >= 4 &&
          safeBytes[0] == 0x50 && safeBytes[1] == 0x4B &&
          safeBytes[2] == 0x03 && safeBytes[3] == 0x04;
      debugPrint('[ExcelImport] Valid ZIP magic (PK\\x03\\x04): $isValidZip');

      if (!isValidZip) {
        debugPrint('[ExcelImport] ❌ File does NOT have ZIP/xlsx magic bytes — it is not a real xlsx file.');
        debugPrint('[ExcelImport]    Actual first bytes: $hexDump');
        debugPrint('[ExcelImport]    Expected:           50 4b 03 04');
        errors.add(
          'The selected file is not a valid .xlsx file. '
          'First bytes: $hexDump (expected: 50 4b 03 04). '
          'Please open the file in Excel, go to File → Save As → .xlsx, and try again.'
        );
        return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
      }

      debugPrint('[ExcelImport] Calling Excel.decodeBytes (length=${safeBytes.length})...');
      workbook = excel_pkg.Excel.decodeBytes(safeBytes);
      debugPrint('[ExcelImport] Excel decoded successfully. Sheets: ${workbook.tables.keys.toList()}');
    } catch (e, st) {
      debugPrint('[ExcelImport] Excel decode FAILED: $e\n$st');
      errors.add('Failed to decode Excel file: $e');
      return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
    }

    // Use first sheet
    final sheetName = workbook.tables.keys.first;
    final sheet = workbook.tables[sheetName];
    if (sheet == null || sheet.rows.isEmpty) {
      errors.add('Excel sheet "$sheetName" is empty.');
      return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
    }

    debugPrint('[ExcelImport] Sheet: $sheetName, rows: ${sheet.rows.length}');

    // Convert sheet rows to List<dynamic> rows (cell.value is dynamic in excel 3.x)
    final List<List<dynamic>> rawRows = sheet.rows.map((row) {
      return row.map((cell) => _unwrapCell(cell?.value)).toList();
    }).toList();

    // Log first 5 raw rows so we can see exactly what the parser produces
    debugPrint('[ExcelImport][Stage-3a] First ${rawRows.length > 5 ? 5 : rawRows.length} raw rows:');
    for (int dbg = 0; dbg < rawRows.length && dbg < 5; dbg++) {
      debugPrint('[ExcelImport][Stage-3a]   Row[$dbg]: ${rawRows[dbg].map((v) => '"$v"(${v?.runtimeType})').toList()}');
    }

    // Find header row
    int headerRowIndex = -1;
    Map<String, int> columnMap = {};
    for (int i = 0; i < rawRows.length; i++) {
      final candidate = _buildColumnMap(rawRows[i]);
      debugPrint('[ExcelImport][Stage-3b] Row[$i] column map attempt: $candidate');
      debugPrint('[ExcelImport][Stage-3b]   raw cells: ${rawRows[i].map((v) => '"${v?.toString().trim().toLowerCase()}"').toList()}');
      if (candidate.containsKey('name') &&
          candidate.containsKey('mobile') &&
          candidate.containsKey('crop')) {
        headerRowIndex = i;
        columnMap = candidate;
        break;
      }
    }

    if (headerRowIndex == -1) {
      errors.add(
          'No valid header row found. Expected columns: "Farmer Name", "Mobile No.", "Crop Type".');
      return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
    }

    debugPrint('[ExcelImport] Header row at index $headerRowIndex, columns: $columnMap');

    // Process data rows
    for (int i = headerRowIndex + 1; i < rawRows.length; i++) {
      final row = rawRows[i];
      final rowNum = i + 1; // 1-indexed for messages

      // Skip completely blank rows silently
      final allBlank = row.every((c) => c == null || c.toString().trim().isEmpty);
      if (allBlank) continue;

      debugPrint('[ExcelImport] Processing row $rowNum: $row');

      String? validationError;

      final name = _cellStr(row, columnMap['name']);
      final mobileRaw = _cellStr(row, columnMap['mobile']);
      final mobile = _normalizeMobile(mobileRaw);
      final village = _cellStr(row, columnMap['village']) ?? '';
      final cropType = _cellStr(row, columnMap['crop']);
      final quantityRaw = _cellStr(row, columnMap['quantity']);
      final quantity = quantityRaw != null ? double.tryParse(quantityRaw) : null;

      debugPrint(
          '[ExcelImport] Row $rowNum → name=$name, mobileRaw=$mobileRaw, mobile=$mobile, '
          'village=$village, crop=$cropType, qty=$quantityRaw→$quantity');

      if (name == null || name.isEmpty) {
        validationError = 'Row $rowNum: Missing Farmer Name.';
      } else if (mobile == null || mobile.length < 10) {
        validationError =
            'Row $rowNum: Missing or invalid Mobile No. (got: "$mobileRaw", normalized: "$mobile").';
      } else if (cropType == null || cropType.isEmpty) {
        validationError = 'Row $rowNum: Missing Crop Type.';
      } else if (quantity == null || quantity <= 0) {
        validationError =
            'Row $rowNum: Missing or invalid Quantity (got: "$quantityRaw").';
      }

      if (validationError != null) {
        debugPrint('[ExcelImport] Skipping row $rowNum: $validationError');
        errors.add(validationError);
        rowsSkipped++;
        continue;
      }

      rows.add(ImportRow(
        farmerName: name!.trim(),
        mobile: mobile!,
        village: village.trim(),
        cropTypeName: cropType!.trim(),
        quantity: quantity!,
      ));
    }

    debugPrint('[ExcelImport] Done: ${rows.length} valid rows, $rowsSkipped skipped, ${errors.length} errors.');
    return ParseResult(rows: rows, errors: errors, rowsSkipped: rowsSkipped);
  }

  // ---------------------------------------------------------------------------
  // CSV parsing
  // ---------------------------------------------------------------------------
  ParseResult _parseCsv(List<int> bytes) {
    final List<ImportRow> rows = [];
    final List<String> errors = [];
    int rowsSkipped = 0;

    debugPrint('[ExcelImport] Decoding CSV (UTF-8)...');
    final csvString = utf8.decode(bytes, allowMalformed: true);
    final List<List<dynamic>> rawRows =
        const CsvToListConverter().convert(csvString);
    debugPrint('[ExcelImport] CSV decoded: ${rawRows.length} raw rows.');

    if (rawRows.isEmpty) {
      errors.add('CSV file is empty.');
      return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
    }

    // Find header row
    int headerRowIndex = -1;
    Map<String, int> columnMap = {};

    for (int i = 0; i < rawRows.length; i++) {
      final candidate = _buildColumnMap(rawRows[i]);
      if (candidate.containsKey('name') &&
          candidate.containsKey('mobile') &&
          candidate.containsKey('crop')) {
        headerRowIndex = i;
        columnMap = candidate;
        break;
      }
    }

    if (headerRowIndex == -1) {
      errors.add(
          'No valid header row found. Expected columns: "Farmer Name", "Mobile No.", "Crop Type".');
      return ParseResult(rows: rows, errors: errors, rowsSkipped: 0);
    }

    // Process data rows
    for (int i = headerRowIndex + 1; i < rawRows.length; i++) {
      final row = rawRows[i];
      final rowNum = i + 1; // 1-indexed for messages

      // Skip completely blank rows silently
      final allBlank = row.every((c) => c == null || c.toString().trim().isEmpty);
      if (allBlank) continue;

      String? validationError;

      final name = _cellStr(row, columnMap['name']);
      final mobileRaw = _cellStr(row, columnMap['mobile']);
      final mobile = _normalizeMobile(mobileRaw);
      final village = _cellStr(row, columnMap['village']) ?? '';
      final cropType = _cellStr(row, columnMap['crop']);
      final quantityRaw = _cellStr(row, columnMap['quantity']);
      final quantity = quantityRaw != null ? double.tryParse(quantityRaw) : null;

      if (name == null || name.isEmpty) {
        validationError = 'Row $rowNum: Missing Farmer Name.';
      } else if (mobile == null || mobile.length < 10) {
        validationError = 'Row $rowNum: Missing or invalid Mobile No.';
      } else if (cropType == null || cropType.isEmpty) {
        validationError = 'Row $rowNum: Missing Crop Type.';
      } else if (quantity == null || quantity <= 0) {
        validationError = 'Row $rowNum: Missing or invalid Quantity.';
      }

      if (validationError != null) {
        errors.add(validationError);
        rowsSkipped++;
        continue;
      }

      rows.add(ImportRow(
        farmerName: name!.trim(),
        mobile: mobile!,
        village: village.trim(),
        cropTypeName: cropType!.trim(),
        quantity: quantity!,
      ));
    }

    return ParseResult(rows: rows, errors: errors, rowsSkipped: rowsSkipped);
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Builds a map of semantic key → column index from a header row.
  Map<String, int> _buildColumnMap(List<dynamic> headerRow) {
    final map = <String, int>{};
    for (int c = 0; c < headerRow.length; c++) {
      final raw = headerRow[c]?.toString().trim().toLowerCase() ?? '';
      if (_nameKeys.contains(raw)) {
        map['name'] = c;
      } else if (_mobileKeys.contains(raw)) {
        map['mobile'] = c;
      } else if (_villageKeys.contains(raw)) {
        map['village'] = c;
      } else if (_cropKeys.contains(raw)) {
        map['crop'] = c;
      } else if (_quantityKeys.contains(raw)) {
        map['quantity'] = c;
      }
      // All other headers (Sr. No., ID, Remarks, etc.) are silently ignored.
    }
    return map;
  }

  /// Safely unwraps any cell value to a plain Dart String/int/double.
  ///
  /// In excel 3.0.0 the `Data.value` getter returns `dynamic`.
  /// It can be a String, int, double, bool, or null directly.
  /// A phone number stored as a number in Excel arrives as a double like
  /// 9876543210.0 — we convert whole-number doubles to int so the full
  /// number of digits is preserved.
  static dynamic _unwrapCell(dynamic cv) {
    if (cv == null) return null;
    // Already a primitive (String, int, double, bool)
    if (cv is String) return cv.trim().isEmpty ? null : cv.trim();
    if (cv is int) return cv;
    if (cv is double) {
      // Whole-number double → int to avoid "9876543210.0" becoming "987654321" after trim
      if (cv == cv.truncateToDouble() && !cv.isInfinite && !cv.isNaN) {
        return cv.toInt();
      }
      return cv;
    }
    if (cv is bool) return cv.toString();
    // Fallback: toString (handles any wrapped CellValue objects from older excel versions)
    final s = cv.toString().trim();
    if (s.isEmpty) return null;
    final d = double.tryParse(s);
    if (d != null) {
      if (d == d.truncateToDouble() && !d.isInfinite && !d.isNaN) return d.toInt();
      return d;
    }
    return s;
  }

  /// Gets the string representation of the cell at [colIndex] in [row].
  String? _cellStr(List<dynamic> row, int? colIndex) {
    if (colIndex == null || colIndex >= row.length) return null;
    final v = row[colIndex];
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// Strips everything that is not a digit, validates length (10–12 digits),
  /// then strips leading country codes (+91 / 91 / 0).
  String? _normalizeMobile(String? raw) {
    if (raw == null) return null;
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    // Must be 10–12 digits (10: plain Indian mobile, 11: with leading 0, 12: with 91 country code)
    if (digits.length < 10 || digits.length > 12) return null;
    if (digits.length == 12 && digits.startsWith('91')) return digits.substring(2);
    if (digits.length == 11 && digits.startsWith('0')) return digits.substring(1);
    return digits;
  }
}

/// Result of parsing a file.
class ParseResult {
  const ParseResult({
    required this.rows,
    required this.errors,
    required this.rowsSkipped,
  });

  final List<ImportRow> rows;
  final List<String> errors;
  final int rowsSkipped;
}
