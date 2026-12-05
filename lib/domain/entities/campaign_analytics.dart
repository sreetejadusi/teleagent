import 'package:equatable/equatable.dart';

class RetentionBuckets extends Equatable {
  final int bucket0To25;
  final int bucket25To50;
  final int bucket50To75;
  final int bucket75To100;

  const RetentionBuckets({
    this.bucket0To25 = 0,
    this.bucket25To50 = 0,
    this.bucket50To75 = 0,
    this.bucket75To100 = 0,
  });

  int get maxBucket {
    return [bucket0To25, bucket25To50, bucket50To75, bucket75To100]
        .fold(0, (a, b) => a > b ? a : b);
  }

  @override
  List<Object?> get props =>
      [bucket0To25, bucket25To50, bucket50To75, bucket75To100];
}

class CampaignAnalytics extends Equatable {
  final int totalTargets;
  final int dialedCount;
  final int answeredCount;
  final int fullListenCount;
  final int earlyHangupCount;
  final int unansweredCount;
  final int busyFailedCount;
  final double answerRatePercent;
  final double fullListenRatePercent;
  final double earlyHangupRatePercent;
  final double avgListenSeconds;
  final double avgListenPercent;
  final int totalDurationSeconds;
  final RetentionBuckets retentionBuckets;

  const CampaignAnalytics({
    required this.totalTargets,
    required this.dialedCount,
    required this.answeredCount,
    required this.fullListenCount,
    required this.earlyHangupCount,
    required this.unansweredCount,
    required this.busyFailedCount,
    required this.answerRatePercent,
    required this.fullListenRatePercent,
    required this.earlyHangupRatePercent,
    required this.avgListenSeconds,
    required this.avgListenPercent,
    required this.totalDurationSeconds,
    required this.retentionBuckets,
  });

  @override
  List<Object?> get props => [
        totalTargets,
        dialedCount,
        answeredCount,
        fullListenCount,
        earlyHangupCount,
        unansweredCount,
        busyFailedCount,
        answerRatePercent,
        fullListenRatePercent,
        earlyHangupRatePercent,
        avgListenSeconds,
        avgListenPercent,
        totalDurationSeconds,
        retentionBuckets,
      ];
}
