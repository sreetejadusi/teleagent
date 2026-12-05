import 'package:hive/hive.dart';
import '../../domain/entities/app_settings_entity.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../../domain/entities/contact_entity.dart';
import '../../domain/entities/recording_entity.dart';

class ContactModel extends HiveObject {
  final String id;
  final String name;
  final String phoneNumber;
  final String normalizedPhone;
  final List<String> tags;
  final String notes;
  final bool isDnc;
  final int callHistoryCount;
  final int createdAtMs;
  final int updatedAtMs;

  ContactModel({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.normalizedPhone,
    required this.tags,
    required this.notes,
    required this.isDnc,
    required this.callHistoryCount,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory ContactModel.fromEntity(ContactEntity e) => ContactModel(
        id: e.id,
        name: e.name,
        phoneNumber: e.phoneNumber,
        normalizedPhone: e.normalizedPhone,
        tags: List<String>.from(e.tags),
        notes: e.notes,
        isDnc: e.isDnc,
        callHistoryCount: e.callHistoryCount,
        createdAtMs: e.createdAt.millisecondsSinceEpoch,
        updatedAtMs: e.updatedAt.millisecondsSinceEpoch,
      );

  ContactEntity toEntity() => ContactEntity(
        id: id,
        name: name,
        phoneNumber: phoneNumber,
        normalizedPhone: normalizedPhone,
        tags: List<String>.from(tags),
        notes: notes,
        isDnc: isDnc,
        callHistoryCount: callHistoryCount,
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      );
}

class ContactModelAdapter extends TypeAdapter<ContactModel> {
  @override
  final int typeId = 0;

  @override
  ContactModel read(BinaryReader reader) {
    final count = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return ContactModel(
      id: fields[0] as String,
      name: fields[1] as String? ?? '',
      phoneNumber: fields[2] as String? ?? '',
      normalizedPhone: fields[3] as String? ?? '',
      tags: (fields[4] as List?)?.cast<String>() ?? <String>[],
      notes: fields[5] as String? ?? '',
      isDnc: fields[6] as bool? ?? false,
      callHistoryCount: fields[7] as int? ?? 0,
      createdAtMs: fields[8] as int? ?? 0,
      updatedAtMs: fields[9] as int? ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, ContactModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.phoneNumber)
      ..writeByte(3)
      ..write(obj.normalizedPhone)
      ..writeByte(4)
      ..write(obj.tags)
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.isDnc)
      ..writeByte(7)
      ..write(obj.callHistoryCount)
      ..writeByte(8)
      ..write(obj.createdAtMs)
      ..writeByte(9)
      ..write(obj.updatedAtMs);
  }
}

class RecordingModel extends HiveObject {
  final String id;
  final String title;
  final String filePath;
  final int durationMs;
  final int sourceIndex;
  final int createdAtMs;
  final int lastUsedAtMs;

  RecordingModel({
    required this.id,
    required this.title,
    required this.filePath,
    required this.durationMs,
    required this.sourceIndex,
    required this.createdAtMs,
    required this.lastUsedAtMs,
  });

  factory RecordingModel.fromEntity(RecordingEntity e) => RecordingModel(
        id: e.id,
        title: e.title,
        filePath: e.filePath,
        durationMs: e.durationMs,
        sourceIndex: e.source.index,
        createdAtMs: e.createdAt.millisecondsSinceEpoch,
        lastUsedAtMs: e.lastUsedAt.millisecondsSinceEpoch,
      );

  RecordingEntity toEntity() => RecordingEntity(
        id: id,
        title: title,
        filePath: filePath,
        durationMs: durationMs,
        source: RecordingSource
            .values[sourceIndex.clamp(0, RecordingSource.values.length - 1)],
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs),
        lastUsedAt: DateTime.fromMillisecondsSinceEpoch(lastUsedAtMs),
      );
}

class RecordingModelAdapter extends TypeAdapter<RecordingModel> {
  @override
  final int typeId = 1;

  @override
  RecordingModel read(BinaryReader reader) {
    final count = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return RecordingModel(
      id: fields[0] as String,
      title: fields[1] as String? ?? 'Voice Clip',
      filePath: fields[2] as String? ?? '',
      durationMs: fields[3] as int? ?? 0,
      sourceIndex: fields[4] as int? ?? 0,
      createdAtMs: fields[5] as int? ?? 0,
      lastUsedAtMs: fields[6] as int? ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, RecordingModel obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.filePath)
      ..writeByte(3)
      ..write(obj.durationMs)
      ..writeByte(4)
      ..write(obj.sourceIndex)
      ..writeByte(5)
      ..write(obj.createdAtMs)
      ..writeByte(6)
      ..write(obj.lastUsedAtMs);
  }
}

class CampaignModel extends HiveObject {
  final String id;
  final String name;
  final List<String> targetContactIds;
  final String recordingId;
  final String recordingTitle;
  final String recordingPath;
  final int recordingDurationMs;
  final int simSlotIndex;
  final String simCarrierName;
  final String? phoneAccountHandleId;
  final int cooldownSeconds;
  final int currentQueueIndex;
  final String statusWire;
  final String? pauseReason;
  final int createdAtMs;
  final int? startedAtMs;
  final int? completedAtMs;

  CampaignModel({
    required this.id,
    required this.name,
    required this.targetContactIds,
    required this.recordingId,
    required this.recordingTitle,
    required this.recordingPath,
    required this.recordingDurationMs,
    required this.simSlotIndex,
    required this.simCarrierName,
    this.phoneAccountHandleId,
    required this.cooldownSeconds,
    required this.currentQueueIndex,
    required this.statusWire,
    this.pauseReason,
    required this.createdAtMs,
    this.startedAtMs,
    this.completedAtMs,
  });

  factory CampaignModel.fromEntity(CampaignEntity e) => CampaignModel(
        id: e.id,
        name: e.name,
        targetContactIds: List<String>.from(e.targetContactIds),
        recordingId: e.recordingId,
        recordingTitle: e.recordingTitle,
        recordingPath: e.recordingPath,
        recordingDurationMs: e.recordingDurationMs,
        simSlotIndex: e.simSlotIndex,
        simCarrierName: e.simCarrierName,
        phoneAccountHandleId: e.phoneAccountHandleId,
        cooldownSeconds: e.cooldownSeconds,
        currentQueueIndex: e.currentQueueIndex,
        statusWire: e.status.wireValue,
        pauseReason: e.pauseReason,
        createdAtMs: e.createdAt.millisecondsSinceEpoch,
        startedAtMs: e.startedAt?.millisecondsSinceEpoch,
        completedAtMs: e.completedAt?.millisecondsSinceEpoch,
      );

  CampaignEntity toEntity() => CampaignEntity(
        id: id,
        name: name,
        targetContactIds: List<String>.from(targetContactIds),
        recordingId: recordingId,
        recordingTitle: recordingTitle,
        recordingPath: recordingPath,
        recordingDurationMs: recordingDurationMs,
        simSlotIndex: simSlotIndex,
        simCarrierName: simCarrierName,
        phoneAccountHandleId: phoneAccountHandleId,
        cooldownSeconds: cooldownSeconds,
        currentQueueIndex: currentQueueIndex,
        status: CampaignStatus.fromWire(statusWire),
        pauseReason: pauseReason,
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs),
        startedAt: startedAtMs != null
            ? DateTime.fromMillisecondsSinceEpoch(startedAtMs!)
            : null,
        completedAt: completedAtMs != null
            ? DateTime.fromMillisecondsSinceEpoch(completedAtMs!)
            : null,
      );
}

class CampaignModelAdapter extends TypeAdapter<CampaignModel> {
  @override
  final int typeId = 2;

  @override
  CampaignModel read(BinaryReader reader) {
    final count = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return CampaignModel(
      id: fields[0] as String,
      name: fields[1] as String? ?? 'Campaign',
      targetContactIds: (fields[2] as List?)?.cast<String>() ?? <String>[],
      recordingId: fields[3] as String? ?? '',
      recordingTitle: fields[4] as String? ?? '',
      recordingPath: fields[5] as String? ?? '',
      recordingDurationMs: fields[6] as int? ?? 0,
      simSlotIndex: fields[7] as int? ?? 0,
      simCarrierName: fields[8] as String? ?? 'SIM 1',
      phoneAccountHandleId: fields[9] as String?,
      cooldownSeconds: fields[10] as int? ?? 60,
      currentQueueIndex: fields[11] as int? ?? 0,
      statusWire: fields[12] as String? ?? 'DRAFT',
      pauseReason: fields[13] as String?,
      createdAtMs: fields[14] as int? ?? 0,
      startedAtMs: fields[15] as int?,
      completedAtMs: fields[16] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, CampaignModel obj) {
    writer
      ..writeByte(17)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.targetContactIds)
      ..writeByte(3)
      ..write(obj.recordingId)
      ..writeByte(4)
      ..write(obj.recordingTitle)
      ..writeByte(5)
      ..write(obj.recordingPath)
      ..writeByte(6)
      ..write(obj.recordingDurationMs)
      ..writeByte(7)
      ..write(obj.simSlotIndex)
      ..writeByte(8)
      ..write(obj.simCarrierName)
      ..writeByte(9)
      ..write(obj.phoneAccountHandleId)
      ..writeByte(10)
      ..write(obj.cooldownSeconds)
      ..writeByte(11)
      ..write(obj.currentQueueIndex)
      ..writeByte(12)
      ..write(obj.statusWire)
      ..writeByte(13)
      ..write(obj.pauseReason)
      ..writeByte(14)
      ..write(obj.createdAtMs)
      ..writeByte(15)
      ..write(obj.startedAtMs)
      ..writeByte(16)
      ..write(obj.completedAtMs);
  }
}

class CampaignLogModel extends HiveObject {
  final String id;
  final String campaignId;
  final String contactId;
  final String contactName;
  final String phoneNumber;
  final int ringDurationMs;
  final int talkDurationMs;
  final int recordingDurationMs;
  final double listenPercentage;
  final String outcomeWire;
  final int simSlotUsed;
  final int timestampMs;

  CampaignLogModel({
    required this.id,
    required this.campaignId,
    required this.contactId,
    required this.contactName,
    required this.phoneNumber,
    required this.ringDurationMs,
    required this.talkDurationMs,
    required this.recordingDurationMs,
    required this.listenPercentage,
    required this.outcomeWire,
    required this.simSlotUsed,
    required this.timestampMs,
  });

  factory CampaignLogModel.fromEntity(CampaignLogEntity e) => CampaignLogModel(
        id: e.id,
        campaignId: e.campaignId,
        contactId: e.contactId,
        contactName: e.contactName,
        phoneNumber: e.phoneNumber,
        ringDurationMs: e.ringDurationMs,
        talkDurationMs: e.talkDurationMs,
        recordingDurationMs: e.recordingDurationMs,
        listenPercentage: e.listenPercentage,
        outcomeWire: e.outcome.wireValue,
        simSlotUsed: e.simSlotUsed,
        timestampMs: e.timestamp.millisecondsSinceEpoch,
      );

  CampaignLogEntity toEntity() => CampaignLogEntity(
        id: id,
        campaignId: campaignId,
        contactId: contactId,
        contactName: contactName,
        phoneNumber: phoneNumber,
        ringDurationMs: ringDurationMs,
        talkDurationMs: talkDurationMs,
        recordingDurationMs: recordingDurationMs,
        listenPercentage: listenPercentage,
        outcome: CallOutcome.fromWire(outcomeWire),
        simSlotUsed: simSlotUsed,
        timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
      );
}

class CampaignLogModelAdapter extends TypeAdapter<CampaignLogModel> {
  @override
  final int typeId = 3;

  @override
  CampaignLogModel read(BinaryReader reader) {
    final count = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return CampaignLogModel(
      id: fields[0] as String,
      campaignId: fields[1] as String? ?? '',
      contactId: fields[2] as String? ?? '',
      contactName: fields[3] as String? ?? '',
      phoneNumber: fields[4] as String? ?? '',
      ringDurationMs: fields[5] as int? ?? 0,
      talkDurationMs: fields[6] as int? ?? 0,
      recordingDurationMs: fields[7] as int? ?? 0,
      listenPercentage: (fields[8] as num?)?.toDouble() ?? 0.0,
      outcomeWire: fields[9] as String? ?? 'FAILED',
      simSlotUsed: fields[10] as int? ?? 0,
      timestampMs: fields[11] as int? ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, CampaignLogModel obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.campaignId)
      ..writeByte(2)
      ..write(obj.contactId)
      ..writeByte(3)
      ..write(obj.contactName)
      ..writeByte(4)
      ..write(obj.phoneNumber)
      ..writeByte(5)
      ..write(obj.ringDurationMs)
      ..writeByte(6)
      ..write(obj.talkDurationMs)
      ..writeByte(7)
      ..write(obj.recordingDurationMs)
      ..writeByte(8)
      ..write(obj.listenPercentage)
      ..writeByte(9)
      ..write(obj.outcomeWire)
      ..writeByte(10)
      ..write(obj.simSlotUsed)
      ..writeByte(11)
      ..write(obj.timestampMs);
  }
}

class AppSettingsModel extends HiveObject {
  final int defaultSimSlot;
  final int defaultCooldownSeconds;
  final String audioInjectionModeWire;
  final int calibratedGainPercent;
  final int hangupDelayMs;
  final int maxRingTimeoutSeconds;
  final bool isMutedByDefault;
  final String? testRecordingId;

  AppSettingsModel({
    required this.defaultSimSlot,
    required this.defaultCooldownSeconds,
    required this.audioInjectionModeWire,
    required this.calibratedGainPercent,
    required this.hangupDelayMs,
    required this.maxRingTimeoutSeconds,
    required this.isMutedByDefault,
    this.testRecordingId,
  });

  factory AppSettingsModel.fromEntity(AppSettingsEntity e) => AppSettingsModel(
        defaultSimSlot: e.defaultSimSlot,
        defaultCooldownSeconds: e.defaultCooldownSeconds,
        audioInjectionModeWire: e.audioInjectionMode.wireValue,
        calibratedGainPercent: e.calibratedGainPercent,
        hangupDelayMs: e.hangupDelayMs,
        maxRingTimeoutSeconds: e.maxRingTimeoutSeconds,
        isMutedByDefault: e.isMutedByDefault,
        testRecordingId: e.testRecordingId,
      );

  AppSettingsEntity toEntity() => AppSettingsEntity(
        defaultSimSlot: defaultSimSlot,
        defaultCooldownSeconds: defaultCooldownSeconds,
        audioInjectionMode:
            AudioInjectionMode.fromWire(audioInjectionModeWire),
        calibratedGainPercent: calibratedGainPercent,
        hangupDelayMs: hangupDelayMs,
        maxRingTimeoutSeconds: maxRingTimeoutSeconds,
        isMutedByDefault: isMutedByDefault,
        testRecordingId: testRecordingId,
      );
}

class AppSettingsModelAdapter extends TypeAdapter<AppSettingsModel> {
  @override
  final int typeId = 4;

  @override
  AppSettingsModel read(BinaryReader reader) {
    final count = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < count; i++) reader.readByte(): reader.read(),
    };
    return AppSettingsModel(
      defaultSimSlot: fields[0] as int? ?? 0,
      defaultCooldownSeconds: fields[1] as int? ?? 60,
      audioInjectionModeWire: fields[2] as String? ?? 'WIRED_LOOPBACK',
      calibratedGainPercent: fields[3] as int? ?? 45,
      hangupDelayMs: fields[4] as int? ?? 1000,
      maxRingTimeoutSeconds: fields[5] as int? ?? 30,
      isMutedByDefault: fields[6] as bool? ?? true,
      testRecordingId: fields[7] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, AppSettingsModel obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.defaultSimSlot)
      ..writeByte(1)
      ..write(obj.defaultCooldownSeconds)
      ..writeByte(2)
      ..write(obj.audioInjectionModeWire)
      ..writeByte(3)
      ..write(obj.calibratedGainPercent)
      ..writeByte(4)
      ..write(obj.hangupDelayMs)
      ..writeByte(5)
      ..write(obj.maxRingTimeoutSeconds)
      ..writeByte(6)
      ..write(obj.isMutedByDefault)
      ..writeByte(7)
      ..write(obj.testRecordingId);
  }
}
