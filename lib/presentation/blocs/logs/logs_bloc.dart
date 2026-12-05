import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/campaign_log_entity.dart';
import '../../../domain/repositories/logs_repository.dart';

sealed class LogsEvent extends Equatable {
  const LogsEvent();
  @override
  List<Object?> get props => [];
}

class LoadAllLogs extends LogsEvent {
  const LoadAllLogs();
}

class SearchLogsChanged extends LogsEvent {
  final String query;
  const SearchLogsChanged(this.query);
  @override
  List<Object?> get props => [query];
}

class CampaignFilterChanged extends LogsEvent {
  final String? campaignId;
  const CampaignFilterChanged(this.campaignId);
  @override
  List<Object?> get props => [campaignId];
}

class OutcomeFilterChanged extends LogsEvent {
  final CallOutcome? outcome;
  const OutcomeFilterChanged(this.outcome);
  @override
  List<Object?> get props => [outcome];
}

class SimFilterChanged extends LogsEvent {
  final int? simSlot;
  const SimFilterChanged(this.simSlot);
  @override
  List<Object?> get props => [simSlot];
}

class DateRangeFilterChanged extends LogsEvent {
  final DateTimeRange? range;
  const DateRangeFilterChanged(this.range);
  @override
  List<Object?> get props => [range];
}

class ClearAllLogFilters extends LogsEvent {
  const ClearAllLogFilters();
}

class LogsState extends Equatable {
  final List<CampaignLogEntity> allLogs;
  final List<CampaignLogEntity> filteredLogs;
  final String searchQuery;
  final String? campaignIdFilter;
  final CallOutcome? outcomeFilter;
  final int? simSlotFilter;
  final DateTimeRange? dateRangeFilter;

  const LogsState({
    this.allLogs = const [],
    this.filteredLogs = const [],
    this.searchQuery = '',
    this.campaignIdFilter,
    this.outcomeFilter,
    this.simSlotFilter,
    this.dateRangeFilter,
  });

  bool get hasFilters =>
      searchQuery.isNotEmpty ||
      campaignIdFilter != null ||
      outcomeFilter != null ||
      simSlotFilter != null ||
      dateRangeFilter != null;

  LogsState copyWith({
    List<CampaignLogEntity>? allLogs,
    List<CampaignLogEntity>? filteredLogs,
    String? searchQuery,
    String? campaignIdFilter,
    bool clearCampaignId = false,
    CallOutcome? outcomeFilter,
    bool clearOutcome = false,
    int? simSlotFilter,
    bool clearSimSlot = false,
    DateTimeRange? dateRangeFilter,
    bool clearDateRange = false,
  }) {
    return LogsState(
      allLogs: allLogs ?? this.allLogs,
      filteredLogs: filteredLogs ?? this.filteredLogs,
      searchQuery: searchQuery ?? this.searchQuery,
      campaignIdFilter: clearCampaignId
          ? null
          : (campaignIdFilter ?? this.campaignIdFilter),
      outcomeFilter:
          clearOutcome ? null : (outcomeFilter ?? this.outcomeFilter),
      simSlotFilter:
          clearSimSlot ? null : (simSlotFilter ?? this.simSlotFilter),
      dateRangeFilter: clearDateRange
          ? null
          : (dateRangeFilter ?? this.dateRangeFilter),
    );
  }

  @override
  List<Object?> get props => [
        allLogs,
        filteredLogs,
        searchQuery,
        campaignIdFilter,
        outcomeFilter,
        simSlotFilter,
        dateRangeFilter,
      ];
}

class LogsBloc extends Bloc<LogsEvent, LogsState> {
  final LogsRepository _repository;

  LogsBloc(this._repository) : super(const LogsState()) {
    on<LoadAllLogs>(_onLoad);
    on<SearchLogsChanged>(_onSearch);
    on<CampaignFilterChanged>(_onCampaign);
    on<OutcomeFilterChanged>(_onOutcome);
    on<SimFilterChanged>(_onSim);
    on<DateRangeFilterChanged>(_onDateRange);
    on<ClearAllLogFilters>(_onClear);
  }

  void _onLoad(LoadAllLogs event, Emitter<LogsState> emit) {
    final all = _repository.getAllNewestFirst();
    emit(_recompute(state.copyWith(allLogs: all)));
  }

  void _onSearch(SearchLogsChanged event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(searchQuery: event.query)));
  }

  void _onCampaign(CampaignFilterChanged event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(
      campaignIdFilter: event.campaignId,
      clearCampaignId: event.campaignId == null,
    )));
  }

  void _onOutcome(OutcomeFilterChanged event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(
      outcomeFilter: event.outcome,
      clearOutcome: event.outcome == null,
    )));
  }

  void _onSim(SimFilterChanged event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(
      simSlotFilter: event.simSlot,
      clearSimSlot: event.simSlot == null,
    )));
  }

  void _onDateRange(DateRangeFilterChanged event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(
      dateRangeFilter: event.range,
      clearDateRange: event.range == null,
    )));
  }

  void _onClear(ClearAllLogFilters event, Emitter<LogsState> emit) {
    emit(_recompute(state.copyWith(
      searchQuery: '',
      clearCampaignId: true,
      clearOutcome: true,
      clearSimSlot: true,
      clearDateRange: true,
    )));
  }

  LogsState _recompute(LogsState draft) {
    final q = draft.searchQuery.trim().toLowerCase();
    final filtered = draft.allLogs.where((log) {
      if (draft.campaignIdFilter != null &&
          log.campaignId != draft.campaignIdFilter) {
        return false;
      }
      if (draft.outcomeFilter != null && log.outcome != draft.outcomeFilter) {
        return false;
      }
      if (draft.simSlotFilter != null &&
          log.simSlotUsed != draft.simSlotFilter) {
        return false;
      }
      if (draft.dateRangeFilter != null) {
        final start = DateUtils.dateOnly(draft.dateRangeFilter!.start);
        final end = DateUtils.dateOnly(draft.dateRangeFilter!.end)
            .add(const Duration(days: 1));
        if (log.timestamp.isBefore(start) || !log.timestamp.isBefore(end)) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final matches = log.contactName.toLowerCase().contains(q) ||
            log.phoneNumber.toLowerCase().contains(q);
        if (!matches) return false;
      }
      return true;
    }).toList();

    return draft.copyWith(filteredLogs: filtered);
  }
}
