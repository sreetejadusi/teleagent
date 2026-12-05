import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/campaign_analytics.dart';
import '../../../domain/entities/campaign_entity.dart';
import '../../../domain/entities/campaign_log_entity.dart';
import '../../../domain/repositories/campaigns_repository.dart';
import '../../../domain/repositories/contacts_repository.dart';
import '../../../domain/repositories/logs_repository.dart';
import '../../../domain/usecases/calculate_campaign_analytics_usecase.dart';

enum DrilldownFilter { all, fullListen, earlyHangup, unanswered }

class CampaignDetailState extends Equatable {
  final CampaignEntity? campaign;
  final List<CampaignLogEntity> allLogs;
  final List<CampaignLogEntity> filteredLogs;
  final CampaignAnalytics? analytics;
  final DrilldownFilter filter;
  final String searchQuery;
  final Set<String> dncContactIds;

  const CampaignDetailState({
    this.campaign,
    this.allLogs = const [],
    this.filteredLogs = const [],
    this.analytics,
    this.filter = DrilldownFilter.all,
    this.searchQuery = '',
    this.dncContactIds = const {},
  });

  CampaignDetailState copyWith({
    CampaignEntity? campaign,
    List<CampaignLogEntity>? allLogs,
    List<CampaignLogEntity>? filteredLogs,
    CampaignAnalytics? analytics,
    DrilldownFilter? filter,
    String? searchQuery,
    Set<String>? dncContactIds,
  }) {
    return CampaignDetailState(
      campaign: campaign ?? this.campaign,
      allLogs: allLogs ?? this.allLogs,
      filteredLogs: filteredLogs ?? this.filteredLogs,
      analytics: analytics ?? this.analytics,
      filter: filter ?? this.filter,
      searchQuery: searchQuery ?? this.searchQuery,
      dncContactIds: dncContactIds ?? this.dncContactIds,
    );
  }

  @override
  List<Object?> get props => [
        campaign,
        allLogs,
        filteredLogs,
        analytics,
        filter,
        searchQuery,
        dncContactIds,
      ];
}

class CampaignDetailCubit extends Cubit<CampaignDetailState> {
  final String campaignId;
  final CampaignsRepository _campaignsRepo;
  final LogsRepository _logsRepo;
  final ContactsRepository _contactsRepo;
  final CalculateCampaignAnalyticsUseCase _analyticsUseCase;

  CampaignDetailCubit({
    required this.campaignId,
    required this._campaignsRepo,
    required this._logsRepo,
    required this._contactsRepo,
    required this._analyticsUseCase,
  }) : super(const CampaignDetailState()) {
    refresh();
  }

  void refresh() {
    final campaign = _campaignsRepo.getById(campaignId);
    if (campaign == null) return;
    final logs = _logsRepo.getByCampaignId(campaignId);
    final analytics = _analyticsUseCase(campaign: campaign, logs: logs);
    final dncIds = _contactsRepo
        .getAll()
        .where((c) => c.isDnc)
        .map((c) => c.id)
        .toSet();

    emit(_applyFilter(
      state.copyWith(
        campaign: campaign,
        allLogs: logs,
        analytics: analytics,
        dncContactIds: dncIds,
      ),
    ));
  }

  void setFilter(DrilldownFilter filter) {
    emit(_applyFilter(state.copyWith(filter: filter)));
  }

  void setSearchQuery(String query) {
    emit(_applyFilter(state.copyWith(searchQuery: query)));
  }

  Future<void> toggleContactDnc(String contactId, bool makeDnc) async {
    await _contactsRepo.toggleDnc(contactId, makeDnc);
    refresh();
  }

  CampaignDetailState _applyFilter(CampaignDetailState s) {
    final q = s.searchQuery.trim().toLowerCase();
    final filtered = s.allLogs.where((log) {
      final matchesFilter = switch (s.filter) {
        DrilldownFilter.all => true,
        DrilldownFilter.fullListen => log.outcome == CallOutcome.fullListen,
        DrilldownFilter.earlyHangup => log.outcome == CallOutcome.earlyHangup,
        DrilldownFilter.unanswered => log.outcome == CallOutcome.unanswered ||
            log.outcome == CallOutcome.busyRejected ||
            log.outcome == CallOutcome.failed,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return log.contactName.toLowerCase().contains(q) ||
          log.phoneNumber.toLowerCase().contains(q);
    }).toList();
    return s.copyWith(filteredLogs: filtered);
  }
}
