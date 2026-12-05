import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:teleagent/core/constants/app_constants.dart';
import 'package:teleagent/data/datasources/hive_database.dart';
import 'package:teleagent/data/repositories/hive_campaigns_repository.dart';
import 'package:teleagent/data/repositories/hive_contacts_repository.dart';
import 'package:teleagent/data/repositories/hive_logs_repository.dart';
import 'package:teleagent/data/repositories/hive_recordings_repository.dart';
import 'package:teleagent/data/repositories/hive_settings_repository.dart';
import 'package:teleagent/domain/entities/app_settings_entity.dart';
import 'package:teleagent/domain/entities/campaign_entity.dart';
import 'package:teleagent/domain/entities/campaign_log_entity.dart';
import 'package:teleagent/domain/entities/contact_entity.dart';
import 'package:teleagent/domain/entities/recording_entity.dart';
import 'package:teleagent/domain/usecases/calculate_campaign_analytics_usecase.dart';

void main() {
  late Directory tempDir;
  late HiveDatabase db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('teleagent_hive_test_');
    db = await HiveDatabase.init(testDirectoryPath: tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('initializes all 5 required Hive boxes and persists typed records', () async {
    expect(db.contactsBox.name, AppConstants.contactsBox);
    expect(db.recordingsBox.name, AppConstants.recordingsBox);
    expect(db.campaignsBox.name, AppConstants.campaignsBox);
    expect(db.campaignLogsBox.name, AppConstants.campaignLogsBox);
    expect(db.settingsBox.name, AppConstants.settingsBox);

    final contactsRepo = HiveContactsRepository(db.contactsBox);
    final now = DateTime.now();
    final res = await contactsRepo.saveManyDeduplicated([
      ContactEntity(
        id: 'c1',
        name: 'Ravi',
        phoneNumber: '+919876543210',
        normalizedPhone: '9876543210',
        tags: const ['VIP'],
        createdAt: now,
        updatedAt: now,
      ),
      ContactEntity(
        id: 'c2',
        name: 'Ravi Dup',
        phoneNumber: '9876543210',
        normalizedPhone: '9876543210',
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    expect(res.added, 1);
    expect(res.skippedDuplicates, 1);

    await contactsRepo.toggleDnc('c1', true);
    expect(contactsRepo.getById('c1')?.isDnc, isTrue);

    final recordingsRepo = HiveRecordingsRepository(db.recordingsBox);
    await recordingsRepo.save(
      RecordingEntity(
        id: 'r1',
        title: 'Older Clip',
        filePath: '/tmp/a.m4a',
        durationMs: 12000,
        source: RecordingSource.mic,
        createdAt: now.subtract(const Duration(hours: 2)),
        lastUsedAt: now.subtract(const Duration(hours: 2)),
      ),
    );
    await recordingsRepo.save(
      RecordingEntity(
        id: 'r2',
        title: 'Recent Clip',
        filePath: '/tmp/b.m4a',
        durationMs: 25000,
        source: RecordingSource.imported,
        createdAt: now.subtract(const Duration(hours: 1)),
        lastUsedAt: now,
      ),
    );
    final recent = recordingsRepo.getAllRecentFirst();
    expect(recent.first.id, 'r2');

    await recordingsRepo.rename('r1', 'Renamed Intro Clip');
    expect(recordingsRepo.getById('r1')?.title, 'Renamed Intro Clip');
    await recordingsRepo.delete('r1');
    expect(recordingsRepo.getById('r1'), isNull);

    final settingsRepo = HiveSettingsRepository(db.settingsBox);
    expect(settingsRepo.getSettings().calibratedGainPercent, 45);
    await settingsRepo.saveSettings(
      const AppSettingsEntity(
        audioInjectionMode: AudioInjectionMode.speakerphone,
        calibratedGainPercent: 85,
      ),
    );
    expect(
      settingsRepo.getSettings().audioInjectionMode,
      AudioInjectionMode.speakerphone,
    );
    expect(settingsRepo.getSettings().calibratedGainPercent, 85);

    final campaignsRepo = HiveCampaignsRepository(db.campaignsBox);
    final logsRepo = HiveLogsRepository(db.campaignLogsBox);
    final campaign = CampaignEntity(
      id: 'camp1',
      name: 'Weekend Sale',
      targetContactIds: const ['c1'],
      recordingId: 'r2',
      recordingTitle: 'Recent Clip',
      recordingPath: '/tmp/b.m4a',
      recordingDurationMs: 25000,
      simSlotIndex: 0,
      simCarrierName: 'Jio',
      cooldownSeconds: 60,
      currentQueueIndex: 1,
      status: CampaignStatus.completed,
      createdAt: now,
    );
    await campaignsRepo.save(campaign);
    await logsRepo.saveLog(
      CampaignLogEntity(
        id: 'l1',
        campaignId: 'camp1',
        contactId: 'c1',
        contactName: 'Ravi',
        phoneNumber: '+919876543210',
        ringDurationMs: 4000,
        talkDurationMs: 25000,
        recordingDurationMs: 25000,
        listenPercentage: 100.0,
        outcome: CallOutcome.fullListen,
        simSlotUsed: 0,
        timestamp: now,
      ),
    );
    expect(campaignsRepo.getAllNewestFirst().length, 1);
    expect(logsRepo.getByCampaignId('camp1').length, 1);
  });

  test('computes KPIs and retention drop-off funnel buckets accurately', () {
    const useCase = CalculateCampaignAnalyticsUseCase();
    final now = DateTime.now();
    final campaign = CampaignEntity(
      id: 'camp',
      name: 'Launch',
      targetContactIds: const ['1', '2', '3', '4', '5'],
      recordingId: 'r1',
      recordingTitle: 'Promo',
      recordingPath: '/tmp/p.m4a',
      recordingDurationMs: 20000,
      simSlotIndex: 0,
      simCarrierName: 'Airtel',
      cooldownSeconds: 60,
      currentQueueIndex: 5,
      status: CampaignStatus.completed,
      createdAt: now,
      startedAt: now.subtract(const Duration(minutes: 5)),
      completedAt: now,
    );

    final logs = [
      CampaignLogEntity(
        id: '1',
        campaignId: 'camp',
        contactId: '1',
        contactName: 'A',
        phoneNumber: '111',
        ringDurationMs: 3000,
        talkDurationMs: 20000,
        recordingDurationMs: 20000,
        listenPercentage: 100,
        outcome: CallOutcome.fullListen,
        simSlotUsed: 0,
        timestamp: now,
      ),
      CampaignLogEntity(
        id: '2',
        campaignId: 'camp',
        contactId: '2',
        contactName: 'B',
        phoneNumber: '222',
        ringDurationMs: 4000,
        talkDurationMs: 12000,
        recordingDurationMs: 20000,
        listenPercentage: 60,
        outcome: CallOutcome.earlyHangup,
        simSlotUsed: 0,
        timestamp: now,
      ),
      CampaignLogEntity(
        id: '3',
        campaignId: 'camp',
        contactId: '3',
        contactName: 'C',
        phoneNumber: '333',
        ringDurationMs: 5000,
        talkDurationMs: 3000,
        recordingDurationMs: 20000,
        listenPercentage: 15,
        outcome: CallOutcome.earlyHangup,
        simSlotUsed: 0,
        timestamp: now,
      ),
      CampaignLogEntity(
        id: '4',
        campaignId: 'camp',
        contactId: '4',
        contactName: 'D',
        phoneNumber: '444',
        ringDurationMs: 30000,
        talkDurationMs: 0,
        recordingDurationMs: 20000,
        listenPercentage: 0,
        outcome: CallOutcome.unanswered,
        simSlotUsed: 0,
        timestamp: now,
      ),
      CampaignLogEntity(
        id: '5',
        campaignId: 'camp',
        contactId: '5',
        contactName: 'E',
        phoneNumber: '555',
        ringDurationMs: 2000,
        talkDurationMs: 0,
        recordingDurationMs: 20000,
        listenPercentage: 0,
        outcome: CallOutcome.busyRejected,
        simSlotUsed: 0,
        timestamp: now,
      ),
    ];

    final analytics = useCase(campaign: campaign, logs: logs);
    expect(analytics.dialedCount, 5);
    expect(analytics.answeredCount, 3);
    expect(analytics.fullListenCount, 1);
    expect(analytics.earlyHangupCount, 2);
    expect(analytics.unansweredCount, 1);
    expect(analytics.busyFailedCount, 1);
    expect(analytics.answerRatePercent, closeTo(60.0, 0.1));
    expect(analytics.fullListenRatePercent, closeTo(33.3, 0.2));
    expect(analytics.earlyHangupRatePercent, closeTo(66.7, 0.2));
    // Retention funnel: all 3 answered entered 0-25%, 2 reached >=25%, 2 reached >=50%, 1 reached >=75%
    expect(analytics.retentionBuckets.bucket0To25, 3);
    expect(analytics.retentionBuckets.bucket25To50, 2);
    expect(analytics.retentionBuckets.bucket50To75, 2);
    expect(analytics.retentionBuckets.bucket75To100, 1);
  });
}
