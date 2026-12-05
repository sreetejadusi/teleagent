import '../entities/recording_entity.dart';

abstract class RecordingsRepository {
  List<RecordingEntity> getAllRecentFirst();
  RecordingEntity? getById(String id);
  Future<void> save(RecordingEntity recording);
  Future<void> rename(String id, String newTitle);
  Future<void> markUsed(String id);
  Future<void> delete(String id);
}
