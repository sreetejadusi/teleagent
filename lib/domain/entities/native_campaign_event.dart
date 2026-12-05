import 'package:equatable/equatable.dart';
import 'campaign_entity.dart';
import 'campaign_log_entity.dart';

class LiveCampaignSnapshot extends Equatable {
  final String campaignId;
  final String campaignName;
  final CampaignStatus status;
  final String subStatus;
  final String? pauseReason;
  final int currentQueueIndex;
  final int totalContacts;
  final String? currentContactId;
  final String? currentContactName;
  final String? currentContactPhone;
  final int recordingDurationMs;
  final int playedMs;
  final int cooldownSeconds;
  final int cooldownRemainingSeconds;
  final int simSlotIndex;
  final String audioMode;
  final int playbackGain;
  final bool muted;
  final int updatedAtMs;

  const LiveCampaignSnapshot({
    required this.campaignId,
    required this.campaignName,
    required this.status,
    required this.subStatus,
    this.pauseReason,
    required this.currentQueueIndex,
    required this.totalContacts,
    this.currentContactId,
    this.currentContactName,
    this.currentContactPhone,
    required this.recordingDurationMs,
    required this.playedMs,
    required this.cooldownSeconds,
    required this.cooldownRemainingSeconds,
    required this.simSlotIndex,
    required this.audioMode,
    required this.playbackGain,
    required this.muted,
    required this.updatedAtMs,
  });

  factory LiveCampaignSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return LiveCampaignSnapshot(
      campaignId: map['campaignId'] as String? ?? '',
      campaignName: map['campaignName'] as String? ?? '',
      status: CampaignStatus.fromWire(map['status'] as String? ?? 'PAUSED'),
      subStatus: map['subStatus'] as String? ?? 'PAUSED',
      pauseReason: map['pauseReason'] as String?,
      currentQueueIndex: (map['currentQueueIndex'] as num?)?.toInt() ?? 0,
      totalContacts: (map['totalContacts'] as num?)?.toInt() ?? 0,
      currentContactId: map['currentContactId'] as String?,
      currentContactName: map['currentContactName'] as String?,
      currentContactPhone: map['currentContactPhone'] as String?,
      recordingDurationMs: (map['recordingDurationMs'] as num?)?.toInt() ?? 0,
      playedMs: (map['playedMs'] as num?)?.toInt() ?? 0,
      cooldownSeconds: (map['cooldownSeconds'] as num?)?.toInt() ?? 60,
      cooldownRemainingSeconds:
          (map['cooldownRemainingSeconds'] as num?)?.toInt() ?? 0,
      simSlotIndex: (map['simSlotIndex'] as num?)?.toInt() ?? 0,
      audioMode: map['audioMode'] as String? ?? 'WIRED_LOOPBACK',
      playbackGain: (map['playbackGain'] as num?)?.toInt() ?? 25,
      muted: map['muted'] as bool? ?? true,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        campaignId,
        campaignName,
        status,
        subStatus,
        pauseReason,
        currentQueueIndex,
        totalContacts,
        currentContactId,
        currentContactName,
        currentContactPhone,
        recordingDurationMs,
        playedMs,
        cooldownSeconds,
        cooldownRemainingSeconds,
        simSlotIndex,
        audioMode,
        playbackGain,
        muted,
        updatedAtMs,
      ];
}

class NativeReconciliationResult {
  final LiveCampaignSnapshot? snapshot;
  final List<CampaignLogEntity> pendingLogs;
  final bool serviceRunning;

  const NativeReconciliationResult({
    this.snapshot,
    this.pendingLogs = const [],
    this.serviceRunning = false,
  });
}
