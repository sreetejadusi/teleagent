import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/native_campaign_event.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../pages/campaign_detail_page.dart';
import 'outcome_badge.dart';

class GlobalCampaignBanner extends StatelessWidget {
  final ServiceLocator locator;

  const GlobalCampaignBanner({
    super.key,
    required this.locator,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CampaignsBloc, CampaignsState>(
      builder: (context, campaignState) {
        final bannerCampaign = campaignState.bannerCampaign;
        final liveSnap = campaignState.activeSnapshot;

        if (bannerCampaign == null && liveSnap == null) {
          return const SizedBox.shrink();
        }

        final campaignId = liveSnap?.campaignId ?? bannerCampaign!.id;
        final title = liveSnap?.campaignName ?? bannerCampaign!.name;
        final status = liveSnap?.status ?? bannerCampaign!.status;

        if (!status.isActiveBannerVisible) {
          return const SizedBox.shrink();
        }

        final queueIndex =
            liveSnap?.currentQueueIndex ?? bannerCampaign!.currentQueueIndex;
        final total =
            liveSnap?.totalContacts ?? bannerCampaign!.totalContacts;

        final contactLine = _resolveContactLine(
          liveSnap: liveSnap,
          campaign: bannerCampaign,
          queueIndex: queueIndex,
        );
        final statusText = _buildStatusBadgeText(liveSnap, bannerCampaign);
        final isMuted = context.select(
          (SettingsBloc b) => b.state.settings.isMutedByDefault,
        );
        final isPaused = status == CampaignStatus.paused;
        final progress =
            total > 0 ? (queueIndex / total).clamp(0.0, 1.0) : 0.0;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Material(
            color: const Color(0xFF1D1824),
            borderRadius: BorderRadius.circular(18),
            elevation: 3,
            shadowColor: AppColors.primary.withValues(alpha: 0.25),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CampaignDetailPage(
                      campaignId: campaignId,
                      locator: locator,
                    ),
                  ),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 8, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Line 1: Campaign Title + Status Badge
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  CampaignStatusBadge(
                                    status: status,
                                    customLabel: statusText,
                                    darkSurface: true,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              // Line 2: Current/Next Contact + Progress
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      contactLine,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFFD5CEDE),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '$queueIndex / $total',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Quick Mute / Live Monitor Toggle
                        IconButton(
                          tooltip: isMuted
                              ? 'Muted (Tap to Live Monitor)'
                              : 'Live Monitor On (Tap to Mute)',
                          onPressed: () {
                            context
                                .read<SettingsBloc>()
                                .add(const ToggleLiveMuteEvent());
                          },
                          icon: Icon(
                            isMuted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            color: isMuted
                                ? const Color(0xFFB5AEC0)
                                : AppColors.primary,
                            size: 22,
                          ),
                        ),
                        // Quick Pause / Resume
                        IconButton(
                          tooltip: isPaused ? 'Resume Campaign' : 'Pause Campaign',
                          onPressed: () {
                            final bloc = context.read<CampaignsBloc>();
                            if (isPaused) {
                              bloc.add(ResumeCampaignEvent(campaignId));
                            } else {
                              bloc.add(const PauseActiveCampaignEvent());
                            }
                          },
                          icon: Icon(
                            isPaused
                                ? Icons.play_circle_fill_rounded
                                : Icons.pause_circle_filled_rounded,
                            color: AppColors.primary,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ),
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _buildStatusBadgeText(
    LiveCampaignSnapshot? snap,
    CampaignEntity? campaign,
  ) {
    final status = snap?.status ?? campaign?.status ?? CampaignStatus.paused;
    if (status == CampaignStatus.paused) {
      final reason = (snap?.pauseReason ?? campaign?.pauseReason)?.trim();
      if (reason != null && reason.isNotEmpty) {
        return 'PAUSED — ${reason.toUpperCase()}';
      }
      return 'PAUSED';
    }
    if (status == CampaignStatus.coolingDown) {
      final rem = snap?.cooldownRemainingSeconds ?? 0;
      return 'COOLDOWN ${DurationFormatter.mmssFromSeconds(rem)}';
    }
    if (snap != null) {
      switch (snap.subStatus) {
        case 'PLAYING':
          final played = DurationFormatter.mmssFromMs(snap.playedMs);
          final total = DurationFormatter.mmssFromMs(snap.recordingDurationMs);
          return 'PLAYING $played / $total';
        case 'RINGING':
          return 'RINGING';
        case 'FINISHING':
          return 'ENDING CALL';
        default:
          return 'DIALING';
      }
    }
    return 'DIALING';
  }

  String _resolveContactLine({
    required LiveCampaignSnapshot? liveSnap,
    required CampaignEntity? campaign,
    required int queueIndex,
  }) {
    if (liveSnap != null &&
        (liveSnap.currentContactPhone?.isNotEmpty ?? false)) {
      final name = liveSnap.currentContactName?.trim();
      final phone = PhoneNormalizer.formatDisplay(liveSnap.currentContactPhone!);
      if (name != null && name.isNotEmpty && name != liveSnap.currentContactPhone) {
        return '$name • $phone';
      }
      return phone;
    }

    if (campaign != null &&
        queueIndex >= 0 &&
        queueIndex < campaign.targetContactIds.length) {
      final contactId = campaign.targetContactIds[queueIndex];
      final contact = locator.contactsRepository.getById(contactId);
      if (contact != null) {
        final phone = PhoneNormalizer.formatDisplay(contact.phoneNumber);
        if (contact.name.trim().isNotEmpty) {
          return '${contact.name.trim()} • $phone';
        }
        return phone;
      }
    }
    return 'Preparing queue...';
  }
}
