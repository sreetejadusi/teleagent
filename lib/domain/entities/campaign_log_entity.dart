import 'package:equatable/equatable.dart';

enum CallOutcome {
  fullListen,
  earlyHangup,
  unanswered,
  busyRejected,
  failed;

  String get wireValue {
    switch (this) {
      case CallOutcome.fullListen:
        return 'FULL_LISTEN';
      case CallOutcome.earlyHangup:
        return 'EARLY_HANGUP';
      case CallOutcome.unanswered:
        return 'UNANSWERED';
      case CallOutcome.busyRejected:
        return 'BUSY_REJECTED';
      case CallOutcome.failed:
        return 'FAILED';
    }
  }

  String get displayLabel {
    switch (this) {
      case CallOutcome.fullListen:
        return 'Full Listen';
      case CallOutcome.earlyHangup:
        return 'Early Hangup';
      case CallOutcome.unanswered:
        return 'Unanswered';
      case CallOutcome.busyRejected:
        return 'Busy / Rejected';
      case CallOutcome.failed:
        return 'Failed';
    }
  }

  static CallOutcome fromWire(String raw) {
    switch (raw.toUpperCase()) {
      case 'FULL_LISTEN':
        return CallOutcome.fullListen;
      case 'EARLY_HANGUP':
        return CallOutcome.earlyHangup;
      case 'UNANSWERED':
        return CallOutcome.unanswered;
      case 'BUSY_REJECTED':
        return CallOutcome.busyRejected;
      default:
        return CallOutcome.failed;
    }
  }

  bool get isAnswered =>
      this == CallOutcome.fullListen || this == CallOutcome.earlyHangup;
}

class CampaignLogEntity extends Equatable {
  final String id;
  final String campaignId;
  final String contactId;
  final String contactName;
  final String phoneNumber;
  final int ringDurationMs;
  final int talkDurationMs;
  final int recordingDurationMs;
  final double listenPercentage;
  final CallOutcome outcome;
  final int simSlotUsed;
  final DateTime timestamp;

  const CampaignLogEntity({
    required this.id,
    required this.campaignId,
    required this.contactId,
    required this.contactName,
    required this.phoneNumber,
    required this.ringDurationMs,
    required this.talkDurationMs,
    required this.recordingDurationMs,
    required this.listenPercentage,
    required this.outcome,
    required this.simSlotUsed,
    required this.timestamp,
  });

  int get listenedSeconds =>
      ((recordingDurationMs * (listenPercentage / 100.0)) / 1000.0).round();

  int get recordingDurationSeconds => (recordingDurationMs / 1000.0).round();

  @override
  List<Object?> get props => [
        id,
        campaignId,
        contactId,
        contactName,
        phoneNumber,
        ringDurationMs,
        talkDurationMs,
        recordingDurationMs,
        listenPercentage,
        outcome,
        simSlotUsed,
        timestamp,
      ];
}
