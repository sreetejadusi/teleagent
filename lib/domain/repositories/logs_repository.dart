import '../entities/campaign_log_entity.dart';

abstract class LogsRepository {
  List<CampaignLogEntity> getAllNewestFirst();
  List<CampaignLogEntity> getByCampaignId(String campaignId);
  Future<void> saveLog(CampaignLogEntity log);
  Future<void> saveLogs(List<CampaignLogEntity> logs);
  Future<void> deleteByCampaignId(String campaignId);
}
