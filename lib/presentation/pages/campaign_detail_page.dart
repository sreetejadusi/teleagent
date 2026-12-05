import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/campaign_analytics.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../blocs/campaign_detail/campaign_detail_cubit.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/contacts/contacts_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../widgets/outcome_badge.dart';
import '../widgets/preflight_dialog.dart';

class CampaignDetailPage extends StatelessWidget {
  final String campaignId;
  final ServiceLocator locator;

  const CampaignDetailPage({
    super.key,
    required this.campaignId,
    required this.locator,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CampaignDetailCubit(
        campaignId: campaignId,
        campaignsRepo: locator.campaignsRepository,
        logsRepo: locator.logsRepository,
        contactsRepo: locator.contactsRepository,
        analyticsUseCase: locator.calculateAnalyticsUseCase,
      ),
      child: _CampaignDetailView(campaignId: campaignId, locator: locator),
    );
  }
}

class _CampaignDetailView extends StatelessWidget {
  final String campaignId;
  final ServiceLocator locator;

  const _CampaignDetailView({
    required this.campaignId,
    required this.locator,
  });

  @override
  Widget build(BuildContext context) {
    return BlocListener<CampaignsBloc, CampaignsState>(
      listener: (context, state) {
        context.read<CampaignDetailCubit>().refresh();
        if (state.lastCreatedCampaignId != null &&
            state.lastCreatedCampaignId != campaignId) {
          final createdId = state.lastCreatedCampaignId!;
          context.read<CampaignsBloc>().add(const ClearCampaignMessageEvent());
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => CampaignDetailPage(
                campaignId: createdId,
                locator: locator,
              ),
            ),
          );
        }
      },
      child: BlocBuilder<CampaignDetailCubit, CampaignDetailState>(
        builder: (context, detailState) {
          final campaign = detailState.campaign;
          final analytics = detailState.analytics;
          if (campaign == null || analytics == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Campaign Analytics')),
              body: const Center(child: Text('Campaign not found.')),
            );
          }

          final liveState = context.watch<CampaignsBloc>().state;
          final liveSnap =
              liveState.activeSnapshot?.campaignId == campaign.id
                  ? liveState.activeSnapshot
                  : null;
          final isMuted = context.select(
            (SettingsBloc b) => b.state.settings.isMutedByDefault,
          );

          final hasRetryable =
              analytics.unansweredCount + analytics.busyFailedCount > 0;

          return Scaffold(
            appBar: AppBar(
              title: Text(campaign.name),
              actions: [
                IconButton(
                  tooltip: 'Export Campaign CSV',
                  onPressed: () => context
                      .read<SettingsBloc>()
                      .add(ExportCampaignReportEvent(campaign)),
                  icon: const Icon(Icons.ios_share_rounded),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                _LiveControlHeader(
                  campaign: campaign,
                  liveStatus: liveSnap?.status ?? campaign.status,
                  liveSubStatus: liveSnap?.subStatus,
                  livePauseReason: liveSnap?.pauseReason ?? campaign.pauseReason,
                  cooldownRemaining: liveSnap?.cooldownRemainingSeconds ?? 0,
                  playedMs: liveSnap?.playedMs ?? 0,
                  recordingMs: campaign.recordingDurationMs,
                  queueIndex:
                      liveSnap?.currentQueueIndex ?? campaign.currentQueueIndex,
                  total: campaign.totalContacts,
                  currentContactLabel: liveSnap?.currentContactName ??
                      liveSnap?.currentContactPhone,
                  isMuted: isMuted,
                  onToggleMute: () => context
                      .read<SettingsBloc>()
                      .add(const ToggleLiveMuteEvent()),
                  onPause: () => context
                      .read<CampaignsBloc>()
                      .add(const PauseActiveCampaignEvent()),
                  onResumeOrStart: () async {
                    final action = await showCampaignPreflightDialog(context);
                    if (!context.mounted || action == PreflightAction.cancel) {
                      return;
                    }
                    final bloc = context.read<CampaignsBloc>();
                    if (campaign.status == CampaignStatus.paused) {
                      bloc.add(ResumeCampaignEvent(campaign.id));
                    } else {
                      bloc.add(LaunchCampaignEvent(campaign.id));
                    }
                  },
                  onStop: () => context
                      .read<CampaignsBloc>()
                      .add(StopCampaignEvent(campaign.id)),
                ),
                const SizedBox(height: 16),
                _KpiGrid(analytics: analytics),
                const SizedBox(height: 16),
                _OutcomeDonutCard(analytics: analytics),
                const SizedBox(height: 16),
                _RetentionBarCard(analytics: analytics),
                if (hasRetryable &&
                    (campaign.status == CampaignStatus.completed ||
                        campaign.status == CampaignStatus.cancelled ||
                        campaign.status == CampaignStatus.paused)) ...[
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () => context
                        .read<CampaignsBloc>()
                        .add(RetryUnansweredCampaignEvent(campaign)),
                    icon: const Icon(Icons.replay_rounded),
                    label: Text(
                      'Retry Unanswered / Busy (${analytics.unansweredCount + analytics.busyFailedCount})',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Campaign Call Logs',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${detailState.filteredLogs.length} calls',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (q) =>
                      context.read<CampaignDetailCubit>().setSearchQuery(q),
                  decoration: const InputDecoration(
                    hintText: 'Filter this campaign\'s logs by name or number...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'All (${detailState.allLogs.length})',
                        selected: detailState.filter == DrilldownFilter.all,
                        onTap: () => context
                            .read<CampaignDetailCubit>()
                            .setFilter(DrilldownFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Full Listen (${analytics.fullListenCount})',
                        selected:
                            detailState.filter == DrilldownFilter.fullListen,
                        onTap: () => context
                            .read<CampaignDetailCubit>()
                            .setFilter(DrilldownFilter.fullListen),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Early Hangup (${analytics.earlyHangupCount})',
                        selected:
                            detailState.filter == DrilldownFilter.earlyHangup,
                        onTap: () => context
                            .read<CampaignDetailCubit>()
                            .setFilter(DrilldownFilter.earlyHangup),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label:
                            'Unanswered (${analytics.unansweredCount + analytics.busyFailedCount})',
                        selected:
                            detailState.filter == DrilldownFilter.unanswered,
                        onTap: () => context
                            .read<CampaignDetailCubit>()
                            .setFilter(DrilldownFilter.unanswered),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (detailState.filteredLogs.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          detailState.allLogs.isEmpty
                              ? 'Call logs will appear here automatically as each contact is dialed.'
                              : 'No calls match this filter.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                else
                  ...detailState.filteredLogs.map(
                    (log) => _DrilldownLogCard(
                      log: log,
                      isDnc: detailState.dncContactIds.contains(log.contactId),
                      onToggleDnc: () async {
                        final currentlyDnc =
                            detailState.dncContactIds.contains(log.contactId);
                        await context
                            .read<CampaignDetailCubit>()
                            .toggleContactDnc(log.contactId, !currentlyDnc);
                        if (context.mounted) {
                          context.read<ContactsBloc>().add(const LoadContacts());
                        }
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LiveControlHeader extends StatelessWidget {
  final CampaignEntity campaign;
  final CampaignStatus liveStatus;
  final String? liveSubStatus;
  final String? livePauseReason;
  final int cooldownRemaining;
  final int playedMs;
  final int recordingMs;
  final int queueIndex;
  final int total;
  final String? currentContactLabel;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onPause;
  final VoidCallback onResumeOrStart;
  final VoidCallback onStop;

  const _LiveControlHeader({
    required this.campaign,
    required this.liveStatus,
    this.liveSubStatus,
    this.livePauseReason,
    required this.cooldownRemaining,
    required this.playedMs,
    required this.recordingMs,
    required this.queueIndex,
    required this.total,
    this.currentContactLabel,
    required this.isMuted,
    required this.onToggleMute,
    required this.onPause,
    required this.onResumeOrStart,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final isRunning = liveStatus == CampaignStatus.running ||
        liveStatus == CampaignStatus.coolingDown;
    final canResumeOrStart = liveStatus == CampaignStatus.paused ||
        liveStatus == CampaignStatus.draft;

    String subtitle;
    if (liveStatus == CampaignStatus.paused) {
      subtitle = livePauseReason ?? 'Paused — Ready to Resume';
    } else if (liveStatus == CampaignStatus.coolingDown) {
      subtitle =
          'Cooldown ${DurationFormatter.mmssFromSeconds(cooldownRemaining)} remaining';
    } else if (liveSubStatus == 'PLAYING') {
      subtitle =
          'Playing Audio ${DurationFormatter.mmssFromMs(playedMs)} / ${DurationFormatter.mmssFromMs(recordingMs)}';
    } else if (isRunning) {
      subtitle = '${liveSubStatus ?? "DIALING"} • ${currentContactLabel ?? ""}';
    } else {
      subtitle =
          '${campaign.recordingTitle} • SIM ${campaign.simSlotIndex + 1}';
    }

    return Card(
      color: const Color(0xFF1D1824),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CampaignStatusBadge(status: liveStatus, darkSurface: true),
                const Spacer(),
                Text(
                  '$queueIndex / $total dialed',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              style: const TextStyle(
                color: Color(0xFFEAE4F2),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total > 0 ? (queueIndex / total).clamp(0.0, 1.0) : 0.0,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.12),
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
            if (isRunning || canResumeOrStart) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: onToggleMute,
                    icon: Icon(
                      isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 18,
                    ),
                    label: Text(isMuted ? 'Quiet Mode' : 'Live Monitor'),
                  ),
                  if (isRunning)
                    FilledButton.tonalIcon(
                      onPressed: onPause,
                      icon: const Icon(Icons.pause_rounded, size: 18),
                      label: const Text('Pause'),
                    ),
                  if (canResumeOrStart)
                    FilledButton.icon(
                      onPressed: onResumeOrStart,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        liveStatus == CampaignStatus.paused
                            ? 'Resume Campaign'
                            : 'Start Campaign',
                      ),
                    ),
                  if (isRunning || liveStatus == CampaignStatus.paused)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF9AA9),
                      ),
                      onPressed: onStop,
                      icon: const Icon(Icons.stop_rounded, size: 18),
                      label: const Text('End Campaign'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  final CampaignAnalytics analytics;
  const _KpiGrid({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        'Progress',
        '${analytics.dialedCount} / ${analytics.totalTargets}',
        Icons.track_changes_rounded,
      ),
      (
        'Answer Rate',
        '${analytics.answerRatePercent.toStringAsFixed(1)}% (${analytics.answeredCount})',
        Icons.call_received_rounded,
      ),
      (
        'Full-Listen Rate',
        '${analytics.fullListenRatePercent.toStringAsFixed(1)}%',
        Icons.verified_rounded,
      ),
      (
        'Early Hangup Rate',
        '${analytics.earlyHangupRatePercent.toStringAsFixed(1)}%',
        Icons.call_end_rounded,
      ),
      (
        'Avg. Listen',
        '${analytics.avgListenSeconds.toStringAsFixed(1)}s • ${analytics.avgListenPercent.toStringAsFixed(0)}%',
        Icons.graphic_eq_rounded,
      ),
      (
        'Unanswered / Busy',
        '${analytics.unansweredCount + analytics.busyFailedCount} • ${DurationFormatter.humanSeconds(analytics.totalDurationSeconds)}',
        Icons.timer_outlined,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.05,
      ),
      itemBuilder: (context, i) {
        final (label, value, icon) = items[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 15, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OutcomeDonutCard extends StatelessWidget {
  final CampaignAnalytics analytics;
  const _OutcomeDonutCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final total = analytics.dialedCount;
    final sections = [
      (
        'Full Listen',
        analytics.fullListenCount,
        AppColors.success,
      ),
      (
        'Early Hangup',
        analytics.earlyHangupCount,
        AppColors.warning,
      ),
      (
        'Unanswered',
        analytics.unansweredCount,
        AppColors.info,
      ),
      (
        'Busy / Failed',
        analytics.busyFailedCount,
        AppColors.danger,
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Call Outcome Split',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            if (total == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('No completed calls yet.')),
              )
            else
              Row(
                children: [
                  SizedBox(
                    width: 140,
                    height: 140,
                    child: PieChart(
                      PieChartData(
                        centerSpaceRadius: 36,
                        sectionsSpace: 3,
                        sections: sections
                            .where((s) => s.$2 > 0)
                            .map(
                              (s) => PieChartSectionData(
                                color: s.$3,
                                value: s.$2.toDouble(),
                                title: '${s.$2}',
                                radius: 30,
                                titleStyle: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      children: sections.map((s) {
                        final pct = total > 0 ? (s.$2 / total * 100) : 0.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: s.$3,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.$1,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '${s.$2} (${pct.toStringAsFixed(0)}%)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _RetentionBarCard extends StatelessWidget {
  final CampaignAnalytics analytics;
  const _RetentionBarCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final buckets = analytics.retentionBuckets;
    final values = [
      buckets.bucket0To25,
      buckets.bucket25To50,
      buckets.bucket50To75,
      buckets.bucket75To100,
    ];
    final labels = ['0–25%', '25–50%', '50–75%', '75–100%'];
    final maxY = (buckets.maxBucket + 2).toDouble().clamp(4.0, 100000.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audio Retention Drop-Off',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Answered callers who stayed through each segment of your recording.',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 170,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (v, _) {
                          if (v % 1 != 0) return const SizedBox.shrink();
                          return Text(
                            v.toInt().toString(),
                            style: const TextStyle(fontSize: 11),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= labels.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              labels[i],
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(4, (i) {
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: values[i].toDouble(),
                          width: 28,
                          color: Color.lerp(
                            AppColors.primary,
                            AppColors.success,
                            i / 3.0,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _DrilldownLogCard extends StatelessWidget {
  final CampaignLogEntity log;
  final bool isDnc;
  final VoidCallback onToggleDnc;

  const _DrilldownLogCard({
    required this.log,
    required this.isDnc,
    required this.onToggleDnc,
  });

  @override
  Widget build(BuildContext context) {
    final ts = DateFormat('dd MMM, hh:mm a').format(log.timestamp);
    final ringSec = (log.ringDurationMs / 1000.0).toStringAsFixed(0);
    final heardText = log.outcome.isAnswered
        ? '${log.listenedSeconds}s / ${log.recordingDurationSeconds}s • ${log.listenPercentage.toStringAsFixed(0)}%'
        : 'Not picked up';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          log.contactName.isNotEmpty
                              ? log.contactName
                              : log.phoneNumber,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutcomeBadge(outcome: log.outcome, compact: true),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${PhoneNormalizer.formatDisplay(log.phoneNumber)} • $ts',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ring: ${ringSec}s • Audio Heard: $heardText',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: isDnc ? 'Marked DNC (Tap to Undo)' : 'Add to DNC',
              onPressed: onToggleDnc,
              icon: Icon(
                isDnc ? Icons.block_rounded : Icons.do_not_disturb_on_outlined,
                color: isDnc
                    ? AppColors.danger
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
