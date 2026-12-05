import 'package:equatable/equatable.dart';

enum CampaignStatus {
  draft,
  running,
  coolingDown,
  paused,
  completed,
  cancelled;

  String get wireValue {
    switch (this) {
      case CampaignStatus.draft:
        return 'DRAFT';
      case CampaignStatus.running:
        return 'RUNNING';
      case CampaignStatus.coolingDown:
        return 'COOLING_DOWN';
      case CampaignStatus.paused:
        return 'PAUSED';
      case CampaignStatus.completed:
        return 'COMPLETED';
      case CampaignStatus.cancelled:
        return 'CANCELLED';
    }
  }

  static CampaignStatus fromWire(String value) {
    switch (value.toUpperCase()) {
      case 'RUNNING':
        return CampaignStatus.running;
      case 'COOLING_DOWN':
        return CampaignStatus.coolingDown;
      case 'PAUSED':
        return CampaignStatus.paused;
      case 'COMPLETED':
        return CampaignStatus.completed;
      case 'CANCELLED':
        return CampaignStatus.cancelled;
      default:
        return CampaignStatus.draft;
    }
  }

  bool get isActiveBannerVisible =>
      this == CampaignStatus.running ||
      this == CampaignStatus.coolingDown ||
      this == CampaignStatus.paused;

  bool get isTerminal =>
      this == CampaignStatus.completed || this == CampaignStatus.cancelled;
}

class CampaignEntity extends Equatable {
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
  final CampaignStatus status;
  final String? pauseReason;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;

  const CampaignEntity({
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
    this.currentQueueIndex = 0,
    this.status = CampaignStatus.draft,
    this.pauseReason,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
  });

  int get totalContacts => targetContactIds.length;

  double get progressFraction {
    if (targetContactIds.isEmpty) return 0.0;
    return (currentQueueIndex / targetContactIds.length).clamp(0.0, 1.0);
  }

  CampaignEntity copyWith({
    String? id,
    String? name,
    List<String>? targetContactIds,
    String? recordingId,
    String? recordingTitle,
    String? recordingPath,
    int? recordingDurationMs,
    int? simSlotIndex,
    String? simCarrierName,
    String? phoneAccountHandleId,
    bool clearPhoneAccountHandleId = false,
    int? cooldownSeconds,
    int? currentQueueIndex,
    CampaignStatus? status,
    String? pauseReason,
    bool clearPauseReason = false,
    DateTime? createdAt,
    DateTime? startedAt,
    DateTime? completedAt,
  }) {
    return CampaignEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      targetContactIds: targetContactIds ?? this.targetContactIds,
      recordingId: recordingId ?? this.recordingId,
      recordingTitle: recordingTitle ?? this.recordingTitle,
      recordingPath: recordingPath ?? this.recordingPath,
      recordingDurationMs: recordingDurationMs ?? this.recordingDurationMs,
      simSlotIndex: simSlotIndex ?? this.simSlotIndex,
      simCarrierName: simCarrierName ?? this.simCarrierName,
      phoneAccountHandleId: clearPhoneAccountHandleId
          ? null
          : (phoneAccountHandleId ?? this.phoneAccountHandleId),
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      currentQueueIndex: currentQueueIndex ?? this.currentQueueIndex,
      status: status ?? this.status,
      pauseReason: clearPauseReason ? null : (pauseReason ?? this.pauseReason),
      createdAt: createdAt ?? this.createdAt,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        targetContactIds,
        recordingId,
        recordingTitle,
        recordingPath,
        recordingDurationMs,
        simSlotIndex,
        simCarrierName,
        phoneAccountHandleId,
        cooldownSeconds,
        currentQueueIndex,
        status,
        pauseReason,
        createdAt,
        startedAt,
        completedAt,
      ];
}
