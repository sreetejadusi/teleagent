import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/utils/csv_helper.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../../domain/entities/contact_entity.dart';
import '../../domain/repositories/export_repository.dart';

class ExportRepositoryImpl implements ExportRepository {
  final DateFormat _dtFmt = DateFormat('yyyy-MM-dd HH:mm:ss');

  Future<Directory> _exportDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/teleagent_exports');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _campaignCsvContent(
    CampaignEntity campaign,
    List<CampaignLogEntity> logs,
  ) {
    final rows = <List<Object?>>[
      [
        'Campaign Name',
        'Contact Name',
        'Phone Number',
        'Outcome',
        'Ring Duration (s)',
        'Talk Duration (s)',
        'Audio Duration (s)',
        'Listen Percentage (%)',
        'SIM Slot',
        'Timestamp',
      ],
      ...logs.map((l) => [
            campaign.name,
            l.contactName,
            l.phoneNumber,
            l.outcome.wireValue,
            (l.ringDurationMs / 1000.0).toStringAsFixed(1),
            (l.talkDurationMs / 1000.0).toStringAsFixed(1),
            (l.recordingDurationMs / 1000.0).toStringAsFixed(1),
            l.listenPercentage.toStringAsFixed(1),
            'SIM ${l.simSlotUsed + 1}',
            _dtFmt.format(l.timestamp),
          ]),
    ];
    return CsvHelper.encodeCsv(rows);
  }

  String _allCallLogsCsvContent(
    List<CampaignLogEntity> logs,
    Map<String, CampaignEntity> campaignById,
  ) {
    final rows = <List<Object?>>[
      [
        'Log ID',
        'Campaign',
        'Contact Name',
        'Phone Number',
        'Outcome',
        'Ring Duration (s)',
        'Talk Duration (s)',
        'Audio Duration (s)',
        'Listen Percentage (%)',
        'SIM Slot',
        'Timestamp',
      ],
      ...logs.map((l) => [
            l.id,
            campaignById[l.campaignId]?.name ?? l.campaignId,
            l.contactName,
            l.phoneNumber,
            l.outcome.wireValue,
            (l.ringDurationMs / 1000.0).toStringAsFixed(1),
            (l.talkDurationMs / 1000.0).toStringAsFixed(1),
            (l.recordingDurationMs / 1000.0).toStringAsFixed(1),
            l.listenPercentage.toStringAsFixed(1),
            'SIM ${l.simSlotUsed + 1}',
            _dtFmt.format(l.timestamp),
          ]),
    ];
    return CsvHelper.encodeCsv(rows);
  }

  String _catalogBackupCsvContent(List<ContactEntity> contacts) {
    final rows = <List<Object?>>[
      [
        'Name',
        'Phone Number',
        'Tags',
        'Notes',
        'DNC',
        'Call Count',
        'Created At',
      ],
      ...contacts.map((c) => [
            c.name,
            c.phoneNumber,
            c.tags.join(';'),
            c.notes,
            c.isDnc ? 'TRUE' : 'FALSE',
            c.callHistoryCount,
            _dtFmt.format(c.createdAt),
          ]),
    ];
    return CsvHelper.encodeCsv(rows);
  }

  @override
  Future<String> exportCampaignCsv({
    required CampaignEntity campaign,
    required List<CampaignLogEntity> logs,
  }) async {
    final dir = await _exportDir();
    final safeName = campaign.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File('${dir.path}/campaign_report_$safeName.csv');
    await file.writeAsString(_campaignCsvContent(campaign, logs));
    return file.path;
  }

  @override
  Future<String> exportAllCallLogsCsv({
    required List<CampaignLogEntity> logs,
    required Map<String, CampaignEntity> campaignById,
  }) async {
    final dir = await _exportDir();
    final file = File('${dir.path}/all_call_logs.csv');
    await file.writeAsString(_allCallLogsCsvContent(logs, campaignById));
    return file.path;
  }

  @override
  Future<String> exportCatalogBackupCsv(List<ContactEntity> contacts) async {
    final dir = await _exportDir();
    final file = File('${dir.path}/catalog_backup.csv');
    await file.writeAsString(_catalogBackupCsvContent(contacts));
    return file.path;
  }

  @override
  Future<String> exportBundleZip({
    required List<CampaignEntity> campaigns,
    required List<CampaignLogEntity> logs,
    required List<ContactEntity> contacts,
    CampaignEntity? focusCampaign,
  }) async {
    final dir = await _exportDir();
    final archive = Archive();
    final campaignById = {for (final c in campaigns) c.id: c};

    final allLogsBytes =
        utf8.encode(_allCallLogsCsvContent(logs, campaignById));
    archive.addFile(
      ArchiveFile('all_call_logs.csv', allLogsBytes.length, allLogsBytes),
    );

    final catalogBytes = utf8.encode(_catalogBackupCsvContent(contacts));
    archive.addFile(
      ArchiveFile('catalog_backup.csv', catalogBytes.length, catalogBytes),
    );

    if (focusCampaign != null) {
      final focusLogs =
          logs.where((l) => l.campaignId == focusCampaign.id).toList();
      final reportBytes =
          utf8.encode(_campaignCsvContent(focusCampaign, focusLogs));
      archive.addFile(
        ArchiveFile('campaign_report.csv', reportBytes.length, reportBytes),
      );
    } else if (campaigns.isNotEmpty) {
      final latest = campaigns.first;
      final latestLogs = logs.where((l) => l.campaignId == latest.id).toList();
      final reportBytes =
          utf8.encode(_campaignCsvContent(latest, latestLogs));
      archive.addFile(
        ArchiveFile('campaign_report.csv', reportBytes.length, reportBytes),
      );
    }

    final zipBytes = ZipEncoder().encode(archive);
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final zipFile = File('${dir.path}/teleagent_export_$stamp.zip');
    await zipFile.writeAsBytes(zipBytes);
    return zipFile.path;
  }

  @override
  Future<void> shareFiles(List<String> filePaths, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: filePaths.map((p) => XFile(p)).toList(),
        subject: subject,
      ),
    );
  }
}
