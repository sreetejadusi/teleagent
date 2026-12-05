import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';

class OutcomeBadge extends StatelessWidget {
  final CallOutcome outcome;
  final bool compact;

  const OutcomeBadge({
    super.key,
    required this.outcome,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (outcome) {
      CallOutcome.fullListen => (
          AppColors.successSoft,
          AppColors.success,
          Icons.check_circle_rounded,
        ),
      CallOutcome.earlyHangup => (
          AppColors.warningSoft,
          AppColors.warning,
          Icons.call_end_rounded,
        ),
      CallOutcome.unanswered => (
          AppColors.infoSoft,
          AppColors.info,
          Icons.phone_missed_rounded,
        ),
      CallOutcome.busyRejected => (
          AppColors.dangerSoft,
          AppColors.danger,
          Icons.phone_disabled_rounded,
        ),
      CallOutcome.failed => (
          AppColors.neutralSoft,
          AppColors.neutral,
          Icons.error_outline_rounded,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 14, color: fg),
          const SizedBox(width: 5),
          Text(
            outcome.displayLabel,
            style: TextStyle(
              color: fg,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class CampaignStatusBadge extends StatelessWidget {
  final CampaignStatus status;
  final String? customLabel;
  final bool darkSurface;

  const CampaignStatusBadge({
    super.key,
    required this.status,
    this.customLabel,
    this.darkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, label) = switch (status) {
      CampaignStatus.draft => (
          AppColors.neutralSoft,
          AppColors.neutral,
          'DRAFT',
        ),
      CampaignStatus.running => (
          darkSurface ? AppColors.primary : AppColors.primarySoft,
          darkSurface ? Colors.white : AppColors.primaryDark,
          'RUNNING',
        ),
      CampaignStatus.coolingDown => (
          darkSurface ? AppColors.info : AppColors.infoSoft,
          darkSurface ? Colors.white : AppColors.info,
          'COOLDOWN',
        ),
      CampaignStatus.paused => (
          darkSurface ? AppColors.warning : AppColors.warningSoft,
          darkSurface ? Colors.white : AppColors.warning,
          'PAUSED',
        ),
      CampaignStatus.completed => (
          AppColors.successSoft,
          AppColors.success,
          'COMPLETED',
        ),
      CampaignStatus.cancelled => (
          AppColors.dangerSoft,
          AppColors.danger,
          'STOPPED',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        customLabel ?? label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
