import 'phone_normalizer.dart';

class ParsedCsvContact {
  final String name;
  final String phoneNumber;
  final List<String> tags;
  final String notes;

  const ParsedCsvContact({
    required this.name,
    required this.phoneNumber,
    this.tags = const [],
    this.notes = '',
  });
}

class CsvHelper {
  CsvHelper._();

  static final RegExp _nameColRegex = RegExp(
    r'^(full[_\s-]?name|customer[_\s-]?name|contact[_\s-]?name|name|first[_\s-]?name|person|client)$',
    caseSensitive: false,
  );
  static final RegExp _phoneColRegex = RegExp(
    r'^(phone([_\s-]?(no|num|number))?|mobile([_\s-]?(no|num|number))?|cell|tel|telephone|contact|whatsapp|number)$',
    caseSensitive: false,
  );
  static final RegExp _tagColRegex = RegExp(
    r'^(tag|tags|group|category|segment|label|labels|status)$',
    caseSensitive: false,
  );
  static final RegExp _notesColRegex = RegExp(
    r'^(note|notes|remark|remarks|comment|comments|description|info)$',
    caseSensitive: false,
  );
  static final RegExp _phoneValueRegex = RegExp(r'^\+?[\d\s\-\(\)\.]{7,20}$');

  static List<List<String>> parseRows(String input) {
    final rows = <List<String>>[];
    final currentRow = <String>[];
    final currentCell = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      if (inQuotes) {
        if (char == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            currentCell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentCell.write(char);
        }
      } else {
        if (char == '"') {
          inQuotes = true;
        } else if (char == ',') {
          currentRow.add(currentCell.toString().trim());
          currentCell.clear();
        } else if (char == '\r') {
          if (i + 1 < input.length && input[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentCell.toString().trim());
          currentCell.clear();
          if (currentRow.any((cell) => cell.isNotEmpty)) {
            rows.add(List<String>.from(currentRow));
          }
          currentRow.clear();
        } else if (char == '\n') {
          currentRow.add(currentCell.toString().trim());
          currentCell.clear();
          if (currentRow.any((cell) => cell.isNotEmpty)) {
            rows.add(List<String>.from(currentRow));
          }
          currentRow.clear();
        } else {
          currentCell.write(char);
        }
      }
    }

    if (currentCell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentCell.toString().trim());
      if (currentRow.any((cell) => cell.isNotEmpty)) {
        rows.add(List<String>.from(currentRow));
      }
    }
    return rows;
  }

  static List<ParsedCsvContact> parseContactsCsv(String rawCsv) {
    final rows = parseRows(rawCsv);
    if (rows.isEmpty) return const [];

    final firstRow = rows.first;
    int? nameIdx;
    int? phoneIdx;
    int? tagIdx;
    int? notesIdx;

    for (var i = 0; i < firstRow.length; i++) {
      final h = firstRow[i].trim();
      if (phoneIdx == null && _phoneColRegex.hasMatch(h)) {
        phoneIdx = i;
      } else if (nameIdx == null && _nameColRegex.hasMatch(h)) {
        nameIdx = i;
      } else if (tagIdx == null && _tagColRegex.hasMatch(h)) {
        tagIdx = i;
      } else if (notesIdx == null && _notesColRegex.hasMatch(h)) {
        notesIdx = i;
      }
    }

    final hasHeader = phoneIdx != null || nameIdx != null || tagIdx != null || notesIdx != null;
    final dataStartIndex = hasHeader ? 1 : 0;

    // Fallback heuristic detection if header didn't specify phone column
    if (phoneIdx == null) {
      final colCount = rows.map((r) => r.length).fold<int>(0, (a, b) => a > b ? a : b);
      var bestPhoneCol = -1;
      var bestScore = 0;
      for (var c = 0; c < colCount; c++) {
        var score = 0;
        for (var r = dataStartIndex; r < rows.length && r < dataStartIndex + 10; r++) {
          if (c < rows[r].length && _phoneValueRegex.hasMatch(rows[r][c]) && PhoneNormalizer.isValid(rows[r][c])) {
            score++;
          }
        }
        if (score > bestScore) {
          bestScore = score;
          bestPhoneCol = c;
        }
      }
      if (bestPhoneCol >= 0) {
        phoneIdx = bestPhoneCol;
        if (nameIdx == null) {
          for (var c = 0; c < colCount; c++) {
            if (c != phoneIdx) {
              nameIdx = c;
              break;
            }
          }
        }
      }
    }

    if (phoneIdx == null) return const [];

    final results = <ParsedCsvContact>[];
    for (var r = dataStartIndex; r < rows.length; r++) {
      final row = rows[r];
      if (phoneIdx >= row.length) continue;
      final rawPhone = row[phoneIdx].trim();
      if (!PhoneNormalizer.isValid(rawPhone)) continue;

      final name = (nameIdx != null && nameIdx < row.length) ? row[nameIdx].trim() : '';
      final rawTag = (tagIdx != null && tagIdx < row.length) ? row[tagIdx].trim() : '';
      final notes = (notesIdx != null && notesIdx < row.length) ? row[notesIdx].trim() : '';

      final tags = rawTag
          .split(RegExp(r'[;|]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      results.add(
        ParsedCsvContact(
          name: name,
          phoneNumber: PhoneNormalizer.normalize(rawPhone),
          tags: tags,
          notes: notes,
        ),
      );
    }

    return results;
  }

  /// Parses freeform bulk paste (comma or newline separated, optionally with `Name, Phone, Tag` or `Name - Phone`).
  static List<ParsedCsvContact> parseBulkPaste(String rawText) {
    final results = <ParsedCsvContact>[];
    final lines = rawText.split(RegExp(r'[\r\n]+'));

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      // Check if line contains multiple comma-separated phone numbers
      final commaParts = trimmed.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      if (commaParts.isNotEmpty && commaParts.every((p) => PhoneNormalizer.isValid(p) && _phoneValueRegex.hasMatch(p))) {
        for (final p in commaParts) {
          results.add(ParsedCsvContact(name: '', phoneNumber: PhoneNormalizer.normalize(p)));
        }
        continue;
      }

      // Check `Name, Phone[, Tag]`
      if (commaParts.length >= 2) {
        final phonePart = commaParts.firstWhere(
          (p) => PhoneNormalizer.isValid(p) && _phoneValueRegex.hasMatch(p),
          orElse: () => '',
        );
        if (phonePart.isNotEmpty) {
          final others = commaParts.where((p) => p != phonePart).toList();
          final name = others.isNotEmpty ? others.first : '';
          final tags = others.length > 1 ? others.sublist(1) : <String>[];
          results.add(
            ParsedCsvContact(
              name: name,
              phoneNumber: PhoneNormalizer.normalize(phonePart),
              tags: tags,
            ),
          );
          continue;
        }
      }

      // Regex search for phone number inside line (e.g. `Ravi Kumar - +91 98765 43210`)
      final match = RegExp(r'(\+?\d[\d\s\-\(\)\.]{6,18}\d)').firstMatch(trimmed);
      if (match != null) {
        final phoneCandidate = match.group(1)!;
        if (PhoneNormalizer.isValid(phoneCandidate)) {
          final left = trimmed.substring(0, match.start).replaceAll(RegExp(r'[-:|,\s]+$'), '').trim();
          results.add(
            ParsedCsvContact(
              name: left,
              phoneNumber: PhoneNormalizer.normalize(phoneCandidate),
            ),
          );
        }
      }
    }

    return results;
  }

  static String encodeCsv(List<List<Object?>> rows) {
    final sb = StringBuffer();
    for (final row in rows) {
      for (var i = 0; i < row.length; i++) {
        if (i > 0) sb.write(',');
        final value = row[i]?.toString() ?? '';
        if (value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r')) {
          sb.write('"${value.replaceAll('"', '""')}"');
        } else {
          sb.write(value);
        }
      }
      sb.writeln();
    }
    return sb.toString();
  }
}
