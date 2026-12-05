import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum AppTab { campaigns, callLogs, catalog, settingsExport }

class ShellState extends Equatable {
  final AppTab activeTab;
  final String? pendingOpenCampaignId;

  const ShellState({
    this.activeTab = AppTab.campaigns,
    this.pendingOpenCampaignId,
  });

  ShellState copyWith({
    AppTab? activeTab,
    String? pendingOpenCampaignId,
    bool clearPendingCampaign = false,
  }) {
    return ShellState(
      activeTab: activeTab ?? this.activeTab,
      pendingOpenCampaignId: clearPendingCampaign
          ? null
          : (pendingOpenCampaignId ?? this.pendingOpenCampaignId),
    );
  }

  @override
  List<Object?> get props => [activeTab, pendingOpenCampaignId];
}

class ShellCubit extends Cubit<ShellState> {
  ShellCubit() : super(const ShellState());

  void selectTab(AppTab tab) {
    emit(state.copyWith(activeTab: tab));
  }

  void requestOpenCampaign(String campaignId) {
    emit(state.copyWith(pendingOpenCampaignId: campaignId));
  }

  void consumeOpenCampaign() {
    emit(state.copyWith(clearPendingCampaign: true));
  }
}
