import 'package:uuid/uuid.dart';
import '../../core/utils/csv_helper.dart';
import '../../core/utils/phone_normalizer.dart';
import '../entities/contact_entity.dart';
import '../repositories/contacts_repository.dart';

class ImportContactsUseCase {
  final ContactsRepository _repository;
  final Uuid _uuid;

  ImportContactsUseCase(this._repository, [Uuid? uuid]) : _uuid = uuid ?? const Uuid();

  Future<({int added, int skippedDuplicates})> fromCsv(String rawCsv) {
    final parsed = CsvHelper.parseContactsCsv(rawCsv);
    return _saveParsed(parsed);
  }

  Future<({int added, int skippedDuplicates})> fromBulkPaste(String rawText) {
    final parsed = CsvHelper.parseBulkPaste(rawText);
    return _saveParsed(parsed);
  }

  Future<({int added, int skippedDuplicates})> single({
    required String name,
    required String phoneNumber,
    List<String> tags = const [],
    String notes = '',
  }) {
    final normalized = PhoneNormalizer.normalize(phoneNumber);
    if (!PhoneNormalizer.isValid(normalized)) {
      return Future.value((added: 0, skippedDuplicates: 0));
    }
    final now = DateTime.now();
    return _repository.saveManyDeduplicated([
      ContactEntity(
        id: _uuid.v4(),
        name: name.trim(),
        phoneNumber: normalized,
        normalizedPhone: PhoneNormalizer.dedupeKey(normalized),
        tags: tags.map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        notes: notes.trim(),
        createdAt: now,
        updatedAt: now,
      ),
    ]);
  }

  Future<({int added, int skippedDuplicates})> _saveParsed(
    List<ParsedCsvContact> parsed,
  ) {
    final now = DateTime.now();
    final entities = parsed.map((p) {
      final norm = PhoneNormalizer.normalize(p.phoneNumber);
      return ContactEntity(
        id: _uuid.v4(),
        name: p.name.trim(),
        phoneNumber: norm,
        normalizedPhone: PhoneNormalizer.dedupeKey(norm),
        tags: p.tags,
        notes: p.notes,
        createdAt: now,
        updatedAt: now,
      );
    }).toList();
    return _repository.saveManyDeduplicated(entities);
  }
}
