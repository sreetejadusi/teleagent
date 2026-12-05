import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/logs/logs_bloc.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/outcome_badge.dart';

class CallLogsPage extends StatefulWidget {
  const CallLogsPage({super.key});

  @override
  State<CallLogsPage> createState() => _CallLogsPageState();
}

class _CallLogsPageState extends State<CallLogsPage> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final campaigns = context.select((CampaignsBloc b) => b.state.campaigns);
    final campaignMap = {for (final c in campaigns) c.id: c};

    return BlocBuilder<LogsBloc, LogsState>(
      builder: (context, state) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          state.campaignIdFilter == null
                              ? 'All Campaigns (${state.filteredLogs.length} logs)'
                              : '${campaignMap[state.campaignIdFilter]?.name ?? "Campaign"} (${state.filteredLogs.length} logs)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (state.campaignIdFilter != null)
                        TextButton(
                          onPressed: () => context
                              .read<LogsBloc>()
                              .add(const CampaignFilterChanged(null)),
                          child: const Text('Show All Campaigns'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _searchController,
                    onChanged: (v) =>
                        context.read<LogsBloc>().add(SearchLogsChanged(v)),
                    decoration: InputDecoration(
                      hintText: 'Search call logs by contact or number...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                context
                                    .read<LogsBloc>()
                                    .add(const SearchLogsChanged(''));
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _CampaignDropdownChip(
                          campaigns: campaigns,
                          selectedId: state.campaignIdFilter,
                          onSelected: (id) => context
                              .read<LogsBloc>()
                              .add(CampaignFilterChanged(id)),
                        ),
                        const SizedBox(width: 8),
                        _OutcomeDropdownChip(
                          selected: state.outcomeFilter,
                          onSelected: (o) => context
                              .read<LogsBloc>()
                              .add(OutcomeFilterChanged(o)),
                        ),
                        const SizedBox(width: 8),
                        _SimFilterChip(
                          selectedSim: state.simSlotFilter,
                          onSelected: (sim) => context
                              .read<LogsBloc>()
                              .add(SimFilterChanged(sim)),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.date_range_rounded, size: 16),
                          label: Text(
                            state.dateRangeFilter == null
                                ? 'Date Range'
                                : '${DateFormat('dd MMM').format(state.dateRangeFilter!.start)} - ${DateFormat('dd MMM').format(state.dateRangeFilter!.end)}',
                          ),
                          onPressed: () async {
                            final picked = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2023),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 1)),
                              initialDateRange: state.dateRangeFilter,
                            );
                            if (picked != null && context.mounted) {
                              context
                                  .read<LogsBloc>()
                                  .add(DateRangeFilterChanged(picked));
                            }
                          },
                        ),
                        if (state.hasFilters) ...[
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.clear_all_rounded, size: 16),
                            label: const Text('Clear'),
                            onPressed: () {
                              _searchController.clear();
                              context
                                  .read<LogsBloc>()
                                  .add(const ClearAllLogFilters());
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: state.filteredLogs.isEmpty
                  ? EmptyStateView(
                      icon: Icons.history_rounded,
                      title: state.allLogs.isEmpty
                          ? 'No Call Logs Recorded Yet'
                          : 'No Logs Match Current Filters',
                      subtitle: state.allLogs.isEmpty
                          ? 'Completed, early-hangup, and unanswered campaign calls will be logged here offline.'
                          : 'Try clearing one of your campaign, outcome, SIM, or date filters.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      itemCount: state.filteredLogs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final log = state.filteredLogs[idx];
                        final campName =
                            campaignMap[log.campaignId]?.name ?? 'Campaign';
                        final ts =
                            DateFormat('dd MMM, hh:mm a').format(log.timestamp);
                        final heardStr = log.outcome.isAnswered
                            ? '${log.listenedSeconds}s/${log.recordingDurationSeconds}s (${log.listenPercentage.toStringAsFixed(0)}%)'
                            : 'Ring ${(log.ringDurationMs / 1000).round()}s';

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        log.contactName.isNotEmpty
                                            ? log.contactName
                                            : PhoneNormalizer.formatDisplay(
                                                log.phoneNumber,
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    OutcomeBadge(
                                      outcome: log.outcome,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${PhoneNormalizer.formatDisplay(log.phoneNumber)} • $campName',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Text(
                                      'SIM ${log.simSlotUsed + 1}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const Text('  •  '),
                                    Text(
                                      heardStr,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      ts,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _CampaignDropdownChip extends StatelessWidget {
  final List<CampaignEntity> campaigns;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  const _CampaignDropdownChip({
    required this.campaigns,
    required this.selectedId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final activeName = selectedId == null
        ? 'All Campaigns'
        : campaigns
                .where((c) => c.id == selectedId)
                .map((c) => c.name)
                .firstOrNull ??
            'Campaign';

    return PopupMenuButton<String?>(
      onSelected: (v) => onSelected(v == '__ALL__' ? null : v),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '__ALL__', child: Text('All Campaigns')),
        ...campaigns.map(
          (c) => PopupMenuItem(value: c.id, child: Text(c.name)),
        ),
      ],
      child: Chip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(activeName),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}

class _OutcomeDropdownChip extends StatelessWidget {
  final CallOutcome? selected;
  final ValueChanged<CallOutcome?> onSelected;

  const _OutcomeDropdownChip({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (v) {
        if (v == '__ALL__') {
          onSelected(null);
        } else {
          onSelected(CallOutcome.fromWire(v));
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: '__ALL__', child: Text('All Outcomes')),
        ...CallOutcome.values.map(
          (o) => PopupMenuItem(
            value: o.wireValue,
            child: Text(o.displayLabel),
          ),
        ),
      ],
      child: Chip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(selected?.displayLabel ?? 'Outcome'),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}

class _SimFilterChip extends StatelessWidget {
  final int? selectedSim;
  final ValueChanged<int?> onSelected;

  const _SimFilterChip({
    required this.selectedSim,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      onSelected: (v) => onSelected(v < 0 ? null : v),
      itemBuilder: (_) => const [
        PopupMenuItem(value: -1, child: Text('All SIMs')),
        PopupMenuItem(value: 0, child: Text('SIM 1')),
        PopupMenuItem(value: 1, child: Text('SIM 2')),
      ],
      child: Chip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(selectedSim == null ? 'SIM' : 'SIM ${selectedSim! + 1}'),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}
