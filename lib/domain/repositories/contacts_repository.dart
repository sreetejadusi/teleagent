import '../entities/contact_entity.dart';

abstract class ContactsRepository {
  List<ContactEntity> getAll();
  ContactEntity? getById(String id);
  Future<void> save(ContactEntity contact);
  Future<({int added, int skippedDuplicates})> saveManyDeduplicated(
    List<ContactEntity> candidates,
  );
  Future<void> toggleDnc(String contactId, bool isDnc);
  Future<void> incrementCallCount(String contactId);
  Future<void> bulkAddTag(List<String> contactIds, String tag);
  Future<void> deleteMany(List<String> contactIds);
}
