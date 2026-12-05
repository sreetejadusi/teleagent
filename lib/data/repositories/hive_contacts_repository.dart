import 'package:hive/hive.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/contact_entity.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../models/hive_adapters.dart';

class HiveContactsRepository implements ContactsRepository {
  final Box<ContactModel> _box;

  HiveContactsRepository(this._box);

  @override
  List<ContactEntity> getAll() {
    final list = _box.values.map((m) => m.toEntity()).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  ContactEntity? getById(String id) => _box.get(id)?.toEntity();

  @override
  Future<void> save(ContactEntity contact) async {
    final key = PhoneNormalizer.dedupeKey(contact.phoneNumber);
    final updated = contact.copyWith(
      normalizedPhone: key,
      updatedAt: DateTime.now(),
    );
    await _box.put(updated.id, ContactModel.fromEntity(updated));
  }

  @override
  Future<({int added, int skippedDuplicates})> saveManyDeduplicated(
    List<ContactEntity> candidates,
  ) async {
    final existingKeys = _box.values
        .map((e) => PhoneNormalizer.dedupeKey(
              e.normalizedPhone.isNotEmpty ? e.normalizedPhone : e.phoneNumber,
            ))
        .where((k) => k.isNotEmpty)
        .toSet();

    var added = 0;
    var skipped = 0;
    final toPut = <String, ContactModel>{};

    for (final c in candidates) {
      final norm = PhoneNormalizer.normalize(c.phoneNumber);
      if (!PhoneNormalizer.isValid(norm)) continue;
      final key = PhoneNormalizer.dedupeKey(norm);
      if (existingKeys.contains(key)) {
        skipped++;
        continue;
      }
      existingKeys.add(key);
      final entity = c.copyWith(
        phoneNumber: norm,
        normalizedPhone: key,
      );
      toPut[entity.id] = ContactModel.fromEntity(entity);
      added++;
    }

    if (toPut.isNotEmpty) {
      await _box.putAll(toPut);
    }
    return (added: added, skippedDuplicates: skipped);
  }

  @override
  Future<void> toggleDnc(String contactId, bool isDnc) async {
    final existing = _box.get(contactId);
    if (existing == null) return;
    final updated = existing.toEntity().copyWith(
          isDnc: isDnc,
          updatedAt: DateTime.now(),
        );
    await _box.put(contactId, ContactModel.fromEntity(updated));
  }

  @override
  Future<void> incrementCallCount(String contactId) async {
    final existing = _box.get(contactId);
    if (existing == null) return;
    final entity = existing.toEntity();
    final updated = entity.copyWith(
      callHistoryCount: entity.callHistoryCount + 1,
      updatedAt: DateTime.now(),
    );
    await _box.put(contactId, ContactModel.fromEntity(updated));
  }

  @override
  Future<void> bulkAddTag(List<String> contactIds, String tag) async {
    final cleanTag = tag.trim();
    if (cleanTag.isEmpty) return;
    final updates = <String, ContactModel>{};
    final now = DateTime.now();

    for (final id in contactIds) {
      final m = _box.get(id);
      if (m == null) continue;
      final e = m.toEntity();
      if (!e.tags.contains(cleanTag)) {
        final nextTags = [...e.tags, cleanTag];
        updates[id] = ContactModel.fromEntity(
          e.copyWith(tags: nextTags, updatedAt: now),
        );
      }
    }
    if (updates.isNotEmpty) {
      await _box.putAll(updates);
    }
  }

  @override
  Future<void> deleteMany(List<String> contactIds) async {
    if (contactIds.isEmpty) return;
    await _box.deleteAll(contactIds);
  }
}
