import 'package:hive/hive.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../../domain/repositories/logs_repository.dart';
import '../models/hive_adapters.dart';

class HiveLogsRepository implements LogsRepository {
  final Box<CampaignLogModel> _box;

  HiveLogsRepository(this._box);

  @override
  List<CampaignLogEntity> getAllNewestFirst() {
    final list = _box.values.map((m) => m.toEntity()).toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  List<CampaignLogEntity> getByCampaignId(String campaignId) {
    final list = _box.values
        .where((m) => m.campaignId == campaignId)
        .map((m) => m.toEntity())
        .toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> saveLog(CampaignLogEntity log) async {
    await _box.put(log.id, CampaignLogModel.fromEntity(log));
  }

  @override
  Future<void> saveLogs(List<CampaignLogEntity> logs) async {
    if (logs.isEmpty) return;
    final entries = <String, CampaignLogModel>{
      for (final log in logs) log.id: CampaignLogModel.fromEntity(log),
    };
    await _box.putAll(entries);
  }

  @override
  Future<void> deleteByCampaignId(String campaignId) async {
    final keys = _box.values
        .where((m) => m.campaignId == campaignId)
        .map((m) => m.id)
        .toList();
    if (keys.isNotEmpty) {
      await _box.deleteAll(keys);
    }
  }
}
