import '../entities/campaign_entity.dart';
import '../repositories/campaigns_repository.dart';
import '../repositories/contacts_repository.dart';
import '../repositories/export_repository.dart';
import '../repositories/logs_repository.dart';

class ExportDataUseCase {
  final ExportRepository _exportRepository;
  final CampaignsRepository _campaignsRepository;
  final LogsRepository _logsRepository;
  final ContactsRepository _contactsRepository;

  const ExportDataUseCase({
    required this._exportRepository,
    required this._campaignsRepository,
    required this._logsRepository,
    required this._contactsRepository,
  });

  Future<void> shareCampaignReport(CampaignEntity campaign) async {
    final logs = _logsRepository.getByCampaignId(campaign.id);
    final path = await _exportRepository.exportCampaignCsv(
      campaign: campaign,
      logs: logs,
    );
    await _exportRepository.shareFiles(
      [path],
      subject: 'TeleAgent Campaign Report: ${campaign.name}',
    );
  }

  Future<void> shareAllCallLogs() async {
    final logs = _logsRepository.getAllNewestFirst();
    final campaigns = _campaignsRepository.getAllNewestFirst();
    final map = {for (final c in campaigns) c.id: c};
    final path = await _exportRepository.exportAllCallLogsCsv(
      logs: logs,
      campaignById: map,
    );
    await _exportRepository.shareFiles(
      [path],
      subject: 'TeleAgent Call Logs Export',
    );
  }

  Future<void> shareCatalogBackup() async {
    final contacts = _contactsRepository.getAll();
    final path = await _exportRepository.exportCatalogBackupCsv(contacts);
    await _exportRepository.shareFiles(
      [path],
      subject: 'TeleAgent Contacts Catalog Backup',
    );
  }

  Future<void> shareFullBundleZip({CampaignEntity? focusCampaign}) async {
    final campaigns = _campaignsRepository.getAllNewestFirst();
    final logs = _logsRepository.getAllNewestFirst();
    final contacts = _contactsRepository.getAll();
    final zipPath = await _exportRepository.exportBundleZip(
      campaigns: campaigns,
      logs: logs,
      contacts: contacts,
      focusCampaign: focusCampaign,
    );
    await _exportRepository.shareFiles(
      [zipPath],
      subject: 'TeleAgent Full Offline Export Bundle',
    );
  }
}
