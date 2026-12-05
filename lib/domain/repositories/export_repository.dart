import '../entities/campaign_entity.dart';
import '../entities/campaign_log_entity.dart';
import '../entities/contact_entity.dart';

abstract class ExportRepository {
  Future<String> exportCampaignCsv({
    required CampaignEntity campaign,
    required List<CampaignLogEntity> logs,
  });

  Future<String> exportAllCallLogsCsv({
    required List<CampaignLogEntity> logs,
    required Map<String, CampaignEntity> campaignById,
  });

  Future<String> exportCatalogBackupCsv(List<ContactEntity> contacts);

  Future<String> exportBundleZip({
    required List<CampaignEntity> campaigns,
    required List<CampaignLogEntity> logs,
    required List<ContactEntity> contacts,
    CampaignEntity? focusCampaign,
  });

  Future<void> shareFiles(List<String> filePaths, {String? subject});
}
