import 'package:hive/hive.dart';
import '../../domain/entities/recording_entity.dart';
import '../../domain/repositories/recordings_repository.dart';
import '../models/hive_adapters.dart';

class HiveRecordingsRepository implements RecordingsRepository {
  final Box<RecordingModel> _box;

  HiveRecordingsRepository(this._box);

  @override
  List<RecordingEntity> getAllRecentFirst() {
    final list = _box.values.map((m) => m.toEntity()).toList();
    list.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return list;
  }

  @override
  RecordingEntity? getById(String id) => _box.get(id)?.toEntity();

  @override
  Future<void> save(RecordingEntity recording) async {
    await _box.put(recording.id, RecordingModel.fromEntity(recording));
  }

  @override
  Future<void> rename(String id, String newTitle) async {
    final existing = _box.get(id);
    if (existing == null) return;
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    final updated = existing.toEntity().copyWith(title: clean);
    await _box.put(id, RecordingModel.fromEntity(updated));
  }

  @override
  Future<void> markUsed(String id) async {
    final existing = _box.get(id);
    if (existing == null) return;
    final updated = existing.toEntity().copyWith(lastUsedAt: DateTime.now());
    await _box.put(id, RecordingModel.fromEntity(updated));
  }

  @override
  Future<void> delete(String id) async {
    await _box.delete(id);
  }
}
