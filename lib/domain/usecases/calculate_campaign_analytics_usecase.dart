import '../entities/campaign_analytics.dart';
import '../entities/campaign_entity.dart';
import '../entities/campaign_log_entity.dart';

class CalculateCampaignAnalyticsUseCase {
  const CalculateCampaignAnalyticsUseCase();

  CampaignAnalytics call({
    required CampaignEntity campaign,
    required List<CampaignLogEntity> logs,
  }) {
    final totalTargets = campaign.totalContacts;
    final dialedCount = logs.length;

    var fullListenCount = 0;
    var earlyHangupCount = 0;
    var unansweredCount = 0;
    var busyFailedCount = 0;

    var answeredListenSecondsSum = 0.0;
    var answeredListenPercentSum = 0.0;

    var b0To25 = 0;
    var b25To50 = 0;
    var b50To75 = 0;
    var b75To100 = 0;

    for (final log in logs) {
      switch (log.outcome) {
        case CallOutcome.fullListen:
          fullListenCount++;
          break;
        case CallOutcome.earlyHangup:
          earlyHangupCount++;
          break;
        case CallOutcome.unanswered:
          unansweredCount++;
          break;
        case CallOutcome.busyRejected:
        case CallOutcome.failed:
          busyFailedCount++;
          break;
      }

      if (log.outcome.isAnswered) {
        final pct = log.listenPercentage.clamp(0.0, 100.0);
        final recSec = log.recordingDurationMs / 1000.0;
        final heardSec = recSec > 0
            ? recSec * (pct / 100.0)
            : (log.talkDurationMs / 1000.0);

        answeredListenSecondsSum += heardSec;
        answeredListenPercentSum += pct;

        // Retention funnel: how many answered callers stayed through each threshold
        b0To25++;
        if (pct >= 25.0) b25To50++;
        if (pct >= 50.0) b50To75++;
        if (pct >= 75.0) b75To100++;
      }
    }

    final answeredCount = fullListenCount + earlyHangupCount;
    final answerRate = dialedCount > 0 ? (answeredCount / dialedCount) * 100.0 : 0.0;
    final fullListenRate =
        answeredCount > 0 ? (fullListenCount / answeredCount) * 100.0 : 0.0;
    final earlyHangupRate =
        answeredCount > 0 ? (earlyHangupCount / answeredCount) * 100.0 : 0.0;
    final avgListenSec =
        answeredCount > 0 ? answeredListenSecondsSum / answeredCount : 0.0;
    final avgListenPct =
        answeredCount > 0 ? answeredListenPercentSum / answeredCount : 0.0;

    int totalDurationSec = 0;
    if (campaign.startedAt != null) {
      final end = campaign.completedAt ?? DateTime.now();
      totalDurationSec = end.difference(campaign.startedAt!).inSeconds.clamp(0, 8640000);
    } else if (logs.isNotEmpty) {
      final sorted = List<CampaignLogEntity>.from(logs)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      totalDurationSec = sorted.last.timestamp
          .difference(sorted.first.timestamp)
          .inSeconds
          .clamp(0, 8640000);
    }

    return CampaignAnalytics(
      totalTargets: totalTargets,
      dialedCount: dialedCount,
      answeredCount: answeredCount,
      fullListenCount: fullListenCount,
      earlyHangupCount: earlyHangupCount,
      unansweredCount: unansweredCount,
      busyFailedCount: busyFailedCount,
      answerRatePercent: answerRate,
      fullListenRatePercent: fullListenRate,
      earlyHangupRatePercent: earlyHangupRate,
      avgListenSeconds: avgListenSec,
      avgListenPercent: avgListenPct,
      totalDurationSeconds: totalDurationSec,
      retentionBuckets: RetentionBuckets(
        bucket0To25: b0To25,
        bucket25To50: b25To50,
        bucket50To75: b50To75,
        bucket75To100: b75To100,
      ),
    );
  }
}
