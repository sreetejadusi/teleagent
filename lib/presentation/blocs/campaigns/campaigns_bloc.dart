import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import '../../../domain/entities/campaign_entity.dart';
import '../../../domain/entities/campaign_log_entity.dart';
import '../../../domain/entities/contact_entity.dart';
import '../../../domain/entities/native_campaign_event.dart';
import '../../../domain/entities/recording_entity.dart';
import '../../../domain/entities/sim_slot_entity.dart';
import '../../../domain/repositories/campaigns_repository.dart';
import '../../../domain/repositories/contacts_repository.dart';
import '../../../domain/repositories/logs_repository.dart';
import '../../../domain/repositories/native_telephony_repository.dart';
import '../../../domain/repositories/recordings_repository.dart';
import '../../../domain/repositories/settings_repository.dart';

sealed class CampaignsEvent extends Equatable {
  const CampaignsEvent();
  @override
  List<Object?> get props => [];
}

class LoadAndReconcileCampaigns extends CampaignsEvent {
  const LoadAndReconcileCampaigns();
}

class CreateAndStartCampaign extends CampaignsEvent {
  final String name;
  final List<String> targetContactIds;
  final RecordingEntity recording;
  final SimSlotEntity simSlot;
  final int cooldownSeconds;
  final bool startImmediately;

  const CreateAndStartCampaign({
    required this.name,
    required this.targetContactIds,
    required this.recording,
    required this.simSlot,
    required this.cooldownSeconds,
    this.startImmediately = true,
  });

  @override
  List<Object?> get props => [
        name,
        targetContactIds,
        recording,
        simSlot,
        cooldownSeconds,
        startImmediately,
      ];
}

class LaunchCampaignEvent extends CampaignsEvent {
  final String campaignId;
  const LaunchCampaignEvent(this.campaignId);
  @override
  List<Object?> get props => [campaignId];
}

class PauseActiveCampaignEvent extends CampaignsEvent {
  final String reason;
  const PauseActiveCampaignEvent({this.reason = 'Paused by User'});
  @override
  List<Object?> get props => [reason];
}

class ResumeCampaignEvent extends CampaignsEvent {
  final String campaignId;
  const ResumeCampaignEvent(this.campaignId);
  @override
  List<Object?> get props => [campaignId];
}

class StopCampaignEvent extends CampaignsEvent {
  final String campaignId;
  const StopCampaignEvent(this.campaignId);
  @override
  List<Object?> get props => [campaignId];
}

class DeleteCampaignEvent extends CampaignsEvent {
  final String campaignId;
  const DeleteCampaignEvent(this.campaignId);
  @override
  List<Object?> get props => [campaignId];
}

class RetryUnansweredCampaignEvent extends CampaignsEvent {
  final CampaignEntity sourceCampaign;
  const RetryUnansweredCampaignEvent(this.sourceCampaign);
  @override
  List<Object?> get props => [sourceCampaign];
}

class ClearCampaignMessageEvent extends CampaignsEvent {
  const ClearCampaignMessageEvent();
}

class _NativeSnapshotReceived extends CampaignsEvent {
  final LiveCampaignSnapshot snapshot;
  const _NativeSnapshotReceived(this.snapshot);
  @override
  List<Object?> get props => [snapshot];
}

class CampaignsState extends Equatable {
  final List<CampaignEntity> campaigns;
  final LiveCampaignSnapshot? activeSnapshot;
  final CampaignEntity? bannerCampaign;
  final String? lastCreatedCampaignId;
  final String? statusMessage;
  final int logsRevision;

  const CampaignsState({
    this.campaigns = const [],
    this.activeSnapshot,
    this.bannerCampaign,
    this.lastCreatedCampaignId,
    this.statusMessage,
    this.logsRevision = 0,
  });

  CampaignEntity? getById(String id) {
    for (final c in campaigns) {
      if (c.id == id) return c;
    }
    return null;
  }

  CampaignsState copyWith({
    List<CampaignEntity>? campaigns,
    LiveCampaignSnapshot? activeSnapshot,
    bool clearActiveSnapshot = false,
    CampaignEntity? bannerCampaign,
    bool clearBannerCampaign = false,
    String? lastCreatedCampaignId,
    bool clearLastCreated = false,
    String? statusMessage,
    bool clearStatusMessage = false,
    int? logsRevision,
  }) {
    return CampaignsState(
      campaigns: campaigns ?? this.campaigns,
      activeSnapshot: clearActiveSnapshot
          ? null
          : (activeSnapshot ?? this.activeSnapshot),
      bannerCampaign: clearBannerCampaign
          ? null
          : (bannerCampaign ?? this.bannerCampaign),
      lastCreatedCampaignId: clearLastCreated
          ? null
          : (lastCreatedCampaignId ?? this.lastCreatedCampaignId),
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
      logsRevision: logsRevision ?? this.logsRevision,
    );
  }

  @override
  List<Object?> get props => [
        campaigns,
        activeSnapshot,
        bannerCampaign,
        lastCreatedCampaignId,
        statusMessage,
        logsRevision,
      ];
}

class CampaignsBloc extends Bloc<CampaignsEvent, CampaignsState> {
  final CampaignsRepository _campaignsRepo;
  final ContactsRepository _contactsRepo;
  final RecordingsRepository _recordingsRepo;
  final LogsRepository _logsRepo;
  final SettingsRepository _settingsRepo;
  final NativeTelephonyRepository _nativeRepo;
  final Uuid _uuid;

  StreamSubscription<LiveCampaignSnapshot>? _snapshotSub;

  CampaignsBloc({
    required this._campaignsRepo,
    required this._contactsRepo,
    required this._recordingsRepo,
    required this._logsRepo,
    required this._settingsRepo,
    required this._nativeRepo,
    Uuid? uuid,
  })  : _uuid = uuid ?? const Uuid(),
        super(const CampaignsState()) {
    on<LoadAndReconcileCampaigns>(_onLoadAndReconcile);
    on<CreateAndStartCampaign>(_onCreateAndStart);
    on<LaunchCampaignEvent>(_onLaunch);
    on<PauseActiveCampaignEvent>(_onPause);
    on<ResumeCampaignEvent>(_onResume);
    on<StopCampaignEvent>(_onStop);
    on<DeleteCampaignEvent>(_onDelete);
    on<RetryUnansweredCampaignEvent>(_onRetryUnanswered);
    on<ClearCampaignMessageEvent>(_onClearMessage);
    on<_NativeSnapshotReceived>(_onNativeSnapshot);

    _snapshotSub = _nativeRepo.campaignEvents.listen((snapshot) {
      add(_NativeSnapshotReceived(snapshot));
    });
  }

  Future<void> _onLoadAndReconcile(
    LoadAndReconcileCampaigns event,
    Emitter<CampaignsState> emit,
  ) async {
    var syncedNewLogs = false;
    LiveCampaignSnapshot? liveSnap;

    try {
      final recon = await _nativeRepo.reconcileNativeState();
      if (recon.pendingLogs.isNotEmpty) {
        await _syncPendingLogsToHive(recon.pendingLogs);
        await _nativeRepo.ackSyncedLogs(
          recon.pendingLogs.map((l) => l.id).toList(),
        );
        syncedNewLogs = true;
      }
      liveSnap = recon.snapshot;

      if (liveSnap != null) {
        await _applySnapshotToHiveCampaign(liveSnap);
      } else {
        // Check if any Hive campaign was left RUNNING/COOLING_DOWN without a live native service
        final all = _campaignsRepo.getAllNewestFirst();
        for (final c in all) {
          if ((c.status == CampaignStatus.running ||
                  c.status == CampaignStatus.coolingDown) &&
              !recon.serviceRunning) {
            await _campaignsRepo.save(
              c.copyWith(
                status: CampaignStatus.paused,
                pauseReason: 'Service Stopped — Ready to Resume',
              ),
            );
          }
        }
      }
    } catch (_) {
      // Safe fallback in unit tests or non-Android host
    }

    final campaigns = _campaignsRepo.getAllNewestFirst();
    final banner = _resolveBannerCampaign(campaigns, liveSnap);

    emit(state.copyWith(
      campaigns: campaigns,
      activeSnapshot: liveSnap,
      clearActiveSnapshot: liveSnap == null || liveSnap.status.isTerminal,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
      logsRevision: syncedNewLogs ? state.logsRevision + 1 : state.logsRevision,
    ));
  }

  Future<void> _onCreateAndStart(
    CreateAndStartCampaign event,
    Emitter<CampaignsState> emit,
  ) async {
    final now = DateTime.now();
    // Filter out any contact marked DNC
    final callableIds = <String>[];
    for (final id in event.targetContactIds) {
      final c = _contactsRepo.getById(id);
      if (c != null && !c.isDnc) {
        callableIds.add(id);
      }
    }

    if (callableIds.isEmpty) {
      emit(state.copyWith(
        statusMessage: 'No callable (non-DNC) contacts selected.',
      ));
      return;
    }

    final campaign = CampaignEntity(
      id: _uuid.v4(),
      name: event.name.trim(),
      targetContactIds: callableIds,
      recordingId: event.recording.id,
      recordingTitle: event.recording.title,
      recordingPath: event.recording.filePath,
      recordingDurationMs: event.recording.durationMs,
      simSlotIndex: event.simSlot.slotIndex,
      simCarrierName: event.simSlot.carrierName,
      phoneAccountHandleId: event.simSlot.phoneAccountHandleId,
      cooldownSeconds: event.cooldownSeconds,
      currentQueueIndex: 0,
      status:
          event.startImmediately ? CampaignStatus.running : CampaignStatus.draft,
      createdAt: now,
      startedAt: event.startImmediately ? now : null,
    );

    await _campaignsRepo.save(campaign);
    await _recordingsRepo.markUsed(event.recording.id);

    if (event.startImmediately) {
      await _startNativeExecution(campaign);
    }

    final all = _campaignsRepo.getAllNewestFirst();
    final banner = _resolveBannerCampaign(all, state.activeSnapshot);
    emit(state.copyWith(
      campaigns: all,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
      lastCreatedCampaignId: campaign.id,
    ));
  }

  Future<void> _onLaunch(
    LaunchCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    final campaign = _campaignsRepo.getById(event.campaignId);
    if (campaign == null) return;
    final updated = campaign.copyWith(
      status: CampaignStatus.running,
      startedAt: campaign.startedAt ?? DateTime.now(),
      clearPauseReason: true,
    );
    await _campaignsRepo.save(updated);
    await _recordingsRepo.markUsed(updated.recordingId);
    await _startNativeExecution(updated);

    final all = _campaignsRepo.getAllNewestFirst();
    final banner = _resolveBannerCampaign(all, state.activeSnapshot);
    emit(state.copyWith(
      campaigns: all,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
    ));
  }

  Future<void> _onPause(
    PauseActiveCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    await _nativeRepo.pauseCampaign(reason: event.reason);
    final activeBanner = _campaignsRepo.getActiveBannerCampaign();
    if (activeBanner != null && state.activeSnapshot == null) {
      await _campaignsRepo.save(
        activeBanner.copyWith(
          status: CampaignStatus.paused,
          pauseReason: event.reason,
        ),
      );
    }
    final all = _campaignsRepo.getAllNewestFirst();
    emit(state.copyWith(
      campaigns: all,
      bannerCampaign: _resolveBannerCampaign(all, state.activeSnapshot),
    ));
  }

  Future<void> _onResume(
    ResumeCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    final campaign = _campaignsRepo.getById(event.campaignId);
    if (campaign == null) return;
    final updated = campaign.copyWith(
      status: CampaignStatus.running,
      clearPauseReason: true,
    );
    await _campaignsRepo.save(updated);

    final queueContacts = _resolveQueueContacts(updated);
    final settings = _settingsRepo.getSettings();
    await _nativeRepo.resumeCampaign(
      campaign: updated,
      queueContacts: queueContacts,
      settings: settings,
    );

    final all = _campaignsRepo.getAllNewestFirst();
    emit(state.copyWith(
      campaigns: all,
      bannerCampaign: _resolveBannerCampaign(all, state.activeSnapshot),
    ));
  }

  Future<void> _onStop(
    StopCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    await _nativeRepo.stopCampaign();
    final existing = _campaignsRepo.getById(event.campaignId);
    if (existing != null && !existing.status.isTerminal) {
      await _campaignsRepo.save(
        existing.copyWith(
          status: CampaignStatus.cancelled,
          pauseReason: 'Stopped by User',
          completedAt: DateTime.now(),
        ),
      );
    }
    final all = _campaignsRepo.getAllNewestFirst();
    final banner = _resolveBannerCampaign(all, null);
    emit(state.copyWith(
      campaigns: all,
      clearActiveSnapshot: true,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
    ));
  }

  Future<void> _onDelete(
    DeleteCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    await _logsRepo.deleteByCampaignId(event.campaignId);
    await _campaignsRepo.delete(event.campaignId);
    final all = _campaignsRepo.getAllNewestFirst();
    final banner = _resolveBannerCampaign(all, state.activeSnapshot);
    emit(state.copyWith(
      campaigns: all,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
      logsRevision: state.logsRevision + 1,
    ));
  }

  Future<void> _onRetryUnanswered(
    RetryUnansweredCampaignEvent event,
    Emitter<CampaignsState> emit,
  ) async {
    final logs = _logsRepo.getByCampaignId(event.sourceCampaign.id);
    final retryContactIds = <String>[];
    final seen = <String>{};

    for (final l in logs) {
      if (l.outcome == CallOutcome.unanswered ||
          l.outcome == CallOutcome.busyRejected ||
          l.outcome == CallOutcome.failed) {
        final contact = _contactsRepo.getById(l.contactId);
        if (contact != null && !contact.isDnc && seen.add(contact.id)) {
          retryContactIds.add(contact.id);
        }
      }
    }

    if (retryContactIds.isEmpty) {
      emit(state.copyWith(
        statusMessage: 'No unanswered or failed contacts left to retry.',
      ));
      return;
    }

    final now = DateTime.now();
    final retryCampaign = CampaignEntity(
      id: _uuid.v4(),
      name: '${event.sourceCampaign.name} (Retry)',
      targetContactIds: retryContactIds,
      recordingId: event.sourceCampaign.recordingId,
      recordingTitle: event.sourceCampaign.recordingTitle,
      recordingPath: event.sourceCampaign.recordingPath,
      recordingDurationMs: event.sourceCampaign.recordingDurationMs,
      simSlotIndex: event.sourceCampaign.simSlotIndex,
      simCarrierName: event.sourceCampaign.simCarrierName,
      phoneAccountHandleId: event.sourceCampaign.phoneAccountHandleId,
      cooldownSeconds: event.sourceCampaign.cooldownSeconds,
      currentQueueIndex: 0,
      status: CampaignStatus.draft,
      createdAt: now,
    );

    await _campaignsRepo.save(retryCampaign);
    final all = _campaignsRepo.getAllNewestFirst();
    emit(state.copyWith(
      campaigns: all,
      lastCreatedCampaignId: retryCampaign.id,
      statusMessage:
          'Created follow-up campaign with ${retryContactIds.length} contacts.',
    ));
  }

  void _onClearMessage(
    ClearCampaignMessageEvent event,
    Emitter<CampaignsState> emit,
  ) {
    emit(state.copyWith(clearStatusMessage: true, clearLastCreated: true));
  }

  Future<void> _onNativeSnapshot(
    _NativeSnapshotReceived event,
    Emitter<CampaignsState> emit,
  ) async {
    final snap = event.snapshot;
    var synced = false;
    try {
      final recon = await _nativeRepo.reconcileNativeState();
      if (recon.pendingLogs.isNotEmpty) {
        await _syncPendingLogsToHive(recon.pendingLogs);
        await _nativeRepo.ackSyncedLogs(
          recon.pendingLogs.map((l) => l.id).toList(),
        );
        synced = true;
      }
    } catch (_) {}

    await _applySnapshotToHiveCampaign(snap);

    final all = _campaignsRepo.getAllNewestFirst();
    final isTerminal = snap.status.isTerminal;
    final banner = _resolveBannerCampaign(all, isTerminal ? null : snap);

    emit(state.copyWith(
      campaigns: all,
      activeSnapshot: isTerminal ? null : snap,
      clearActiveSnapshot: isTerminal,
      bannerCampaign: banner,
      clearBannerCampaign: banner == null,
      logsRevision: synced ? state.logsRevision + 1 : state.logsRevision,
    ));
  }

  Future<void> _startNativeExecution(CampaignEntity campaign) async {
    final queueContacts = _resolveQueueContacts(campaign);
    final settings = _settingsRepo.getSettings();
    await _nativeRepo.startCampaign(
      campaign: campaign,
      queueContacts: queueContacts,
      settings: settings,
    );
  }

  List<ContactEntity> _resolveQueueContacts(CampaignEntity campaign) {
    final list = <ContactEntity>[];
    for (final id in campaign.targetContactIds) {
      final c = _contactsRepo.getById(id);
      if (c != null) {
        list.add(c);
      }
    }
    return list;
  }

  Future<void> _syncPendingLogsToHive(List<CampaignLogEntity> pending) async {
    final existingIds =
        _logsRepo.getAllNewestFirst().map((e) => e.id).toSet();
    final newLogs =
        pending.where((l) => !existingIds.contains(l.id)).toList();
    if (newLogs.isEmpty) return;

    await _logsRepo.saveLogs(newLogs);
    for (final log in newLogs) {
      await _contactsRepo.incrementCallCount(log.contactId);
    }
  }

  Future<void> _applySnapshotToHiveCampaign(LiveCampaignSnapshot snap) async {
    final existing = _campaignsRepo.getById(snap.campaignId);
    if (existing == null) return;
    final updated = existing.copyWith(
      status: snap.status,
      currentQueueIndex: snap.currentQueueIndex,
      pauseReason: snap.pauseReason,
      clearPauseReason: snap.pauseReason == null,
      completedAt: snap.status.isTerminal
          ? (existing.completedAt ?? DateTime.now())
          : existing.completedAt,
    );
    await _campaignsRepo.save(updated);
  }

  CampaignEntity? _resolveBannerCampaign(
    List<CampaignEntity> campaigns,
    LiveCampaignSnapshot? snap,
  ) {
    if (snap != null && !snap.status.isTerminal) {
      for (final c in campaigns) {
        if (c.id == snap.campaignId) return c;
      }
    }
    for (final c in campaigns) {
      if (c.status.isActiveBannerVisible) return c;
    }
    return null;
  }

  @override
  Future<void> close() async {
    await _snapshotSub?.cancel();
    return super.close();
  }
}
