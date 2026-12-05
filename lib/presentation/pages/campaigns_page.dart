import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../domain/entities/campaign_entity.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/logs/logs_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../blocs/shell/shell_cubit.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/outcome_badge.dart';
import '../widgets/preflight_dialog.dart';
import 'campaign_detail_page.dart';
import 'campaign_wizard_page.dart';

class CampaignsPage extends StatelessWidget {
  final ServiceLocator locator;

  const CampaignsPage({super.key, required this.locator});

  @override
  Widget build(BuildContext context) {
    final preflight = context.select((SettingsBloc b) => b.state.preflight);
    final needsSetup =
        !preflight.isDefaultDialer || !preflight.hasRequiredPermissions;

    return BlocConsumer<CampaignsBloc, CampaignsState>(
      listener: (context, state) {
        if (state.statusMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.statusMessage!)),
          );
          context
              .read<CampaignsBloc>()
              .add(const ClearCampaignMessageEvent());
        }
      },
      builder: (context, state) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: CustomScrollView(
            slivers: [
              if (needsSetup)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: _SetupWarningCard(
                      isDefaultDialer: preflight.isDefaultDialer,
                      hasPerms: preflight.hasRequiredPermissions,
                      onRequestPerms: () => context
                          .read<SettingsBloc>()
                          .add(const RequestAllPermissionsEvent()),
                      onRequestDialer: () => context
                          .read<SettingsBloc>()
                          .add(const RequestDefaultDialerRoleEvent()),
                    ),
                  ),
                ),
              if (state.campaigns.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyStateView(
                    icon: Icons.campaign_rounded,
                    title: 'No Voice Campaigns Yet',
                    subtitle:
                        'Create an offline automated voice-broadcast campaign using contacts from your Catalog and a local voice clip.',
                    actionLabel: 'Create Campaign',
                    onAction: () => _openWizard(context),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  sliver: SliverList.separated(
                    itemCount: state.campaigns.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final campaign = state.campaigns[idx];
                      return _CampaignCard(
                        campaign: campaign,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CampaignDetailPage(
                              campaignId: campaign.id,
                              locator: locator,
                            ),
                          ),
                        ),
                        onLaunchOrResume: () async {
                          final action =
                              await showCampaignPreflightDialog(context);
                          if (!context.mounted ||
                              action == PreflightAction.cancel) {
                            return;
                          }
                          final bloc = context.read<CampaignsBloc>();
                          if (campaign.status == CampaignStatus.paused) {
                            bloc.add(ResumeCampaignEvent(campaign.id));
                          } else {
                            bloc.add(LaunchCampaignEvent(campaign.id));
                          }
                        },
                        onPause: () => context
                            .read<CampaignsBloc>()
                            .add(const PauseActiveCampaignEvent()),
                        onViewLogs: () {
                          context
                              .read<LogsBloc>()
                              .add(CampaignFilterChanged(campaign.id));
                          context
                              .read<ShellCubit>()
                              .selectTab(AppTab.callLogs);
                        },
                        onDelete: () => _confirmDelete(context, campaign),
                      );
                    },
                  ),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openWizard(context),
            icon: const Icon(Icons.add_call),
            label: const Text(
              'New Campaign',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
      },
    );
  }

  void _openWizard(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CampaignWizardPage(locator: locator),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    CampaignEntity campaign,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Campaign?'),
        content: Text(
          'Delete "${campaign.name}" and its local call logs? Contacts remain in your Catalog.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      context.read<CampaignsBloc>().add(DeleteCampaignEvent(campaign.id));
    }
  }
}

class _SetupWarningCard extends StatelessWidget {
  final bool isDefaultDialer;
  final bool hasPerms;
  final VoidCallback onRequestPerms;
  final VoidCallback onRequestDialer;

  const _SetupWarningCard({
    required this.isDefaultDialer,
    required this.hasPerms,
    required this.onRequestPerms,
    required this.onRequestDialer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, color: AppColors.primaryDark, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Complete Phone Setup to Dial Offline',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'TeleAgent uses Android InCallService to detect exact recipient pickup and auto-pause on incoming personal calls.',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF5D202E)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!hasPerms)
                FilledButton.tonal(
                  onPressed: onRequestPerms,
                  child: const Text('Grant Permissions'),
                ),
              if (!isDefaultDialer)
                FilledButton(
                  onPressed: onRequestDialer,
                  child: const Text('Set as Default Phone App'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CampaignCard extends StatelessWidget {
  final CampaignEntity campaign;
  final VoidCallback onTap;
  final VoidCallback onLaunchOrResume;
  final VoidCallback onPause;
  final VoidCallback onViewLogs;
  final VoidCallback onDelete;

  const _CampaignCard({
    required this.campaign,
    required this.onTap,
    required this.onLaunchOrResume,
    required this.onPause,
    required this.onViewLogs,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM, hh:mm a').format(campaign.createdAt);
    final isRunning = campaign.status == CampaignStatus.running ||
        campaign.status == CampaignStatus.coolingDown;
    final canStartOrResume = campaign.status == CampaignStatus.draft ||
        campaign.status == CampaignStatus.paused;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          campaign.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${campaign.recordingTitle} (${DurationFormatter.compactMs(campaign.recordingDurationMs)}) • $dateStr',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  CampaignStatusBadge(status: campaign.status),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: campaign.progressFraction,
                  minHeight: 7,
                  backgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    campaign.status == CampaignStatus.completed
                        ? AppColors.success
                        : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _MiniMeta(
                    icon: Icons.people_outline_rounded,
                    text: '${campaign.currentQueueIndex}/${campaign.totalContacts}',
                  ),
                  const SizedBox(width: 12),
                  _MiniMeta(
                    icon: Icons.sim_card_outlined,
                    text: 'SIM ${campaign.simSlotIndex + 1}',
                  ),
                  const SizedBox(width: 12),
                  _MiniMeta(
                    icon: Icons.timer_outlined,
                    text: DurationFormatter.humanSeconds(
                      campaign.cooldownSeconds,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onViewLogs,
                    icon: const Icon(Icons.list_alt_rounded, size: 17),
                    label: const Text('Logs'),
                  ),
                  const SizedBox(width: 4),
                  if (isRunning)
                    FilledButton.tonalIcon(
                      onPressed: onPause,
                      icon: const Icon(Icons.pause_rounded, size: 18),
                      label: const Text('Pause'),
                    )
                  else if (canStartOrResume)
                    FilledButton.icon(
                      onPressed: onLaunchOrResume,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        campaign.status == CampaignStatus.paused
                            ? 'Resume'
                            : 'Start',
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Delete Campaign',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMeta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _MiniMeta({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
