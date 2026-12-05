import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/app_settings_entity.dart';
import '../../../domain/entities/campaign_entity.dart';
import '../../../domain/entities/preflight_status.dart';
import '../../../domain/repositories/native_telephony_repository.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/usecases/export_data_usecase.dart';

sealed class SettingsEvent extends Equatable {
  const SettingsEvent();
  @override
  List<Object?> get props => [];
}

class LoadSettingsAndPreflight extends SettingsEvent {
  const LoadSettingsAndPreflight();
}

class RefreshPreflight extends SettingsEvent {
  const RefreshPreflight();
}

class RequestAllPermissionsEvent extends SettingsEvent {
  const RequestAllPermissionsEvent();
}

class RequestDefaultDialerRoleEvent extends SettingsEvent {
  const RequestDefaultDialerRoleEvent();
}

class RequestBatteryOptimizationEvent extends SettingsEvent {
  const RequestBatteryOptimizationEvent();
}

class UpdateSettingsEvent extends SettingsEvent {
  final AppSettingsEntity settings;
  const UpdateSettingsEvent(this.settings);
  @override
  List<Object?> get props => [settings];
}

class ToggleLiveMuteEvent extends SettingsEvent {
  const ToggleLiveMuteEvent();
}

class TestLoopbackAudioEvent extends SettingsEvent {
  final String? filePath;
  const TestLoopbackAudioEvent({this.filePath});
  @override
  List<Object?> get props => [filePath];
}

class StopTestAudioEvent extends SettingsEvent {
  const StopTestAudioEvent();
}

class ExportCampaignReportEvent extends SettingsEvent {
  final CampaignEntity campaign;
  const ExportCampaignReportEvent(this.campaign);
  @override
  List<Object?> get props => [campaign];
}

class ExportAllCallLogsEvent extends SettingsEvent {
  const ExportAllCallLogsEvent();
}

class ExportCatalogBackupEvent extends SettingsEvent {
  const ExportCatalogBackupEvent();
}

class ExportBundleZipEvent extends SettingsEvent {
  final CampaignEntity? focusCampaign;
  const ExportBundleZipEvent({this.focusCampaign});
  @override
  List<Object?> get props => [focusCampaign];
}

class ClearSettingsMessage extends SettingsEvent {
  const ClearSettingsMessage();
}

class _HardwareStateUpdated extends SettingsEvent {
  final bool wiredConnected;
  final String? deviceName;
  const _HardwareStateUpdated(this.wiredConnected, this.deviceName);
  @override
  List<Object?> get props => [wiredConnected, deviceName];
}

class _TestAudioFinished extends SettingsEvent {
  const _TestAudioFinished();
}

class SettingsState extends Equatable {
  final AppSettingsEntity settings;
  final PreflightStatus preflight;
  final bool isTestingAudio;
  final bool isExporting;
  final String? statusMessage;

  const SettingsState({
    this.settings = const AppSettingsEntity(),
    this.preflight = const PreflightStatus.empty(),
    this.isTestingAudio = false,
    this.isExporting = false,
    this.statusMessage,
  });

  SettingsState copyWith({
    AppSettingsEntity? settings,
    PreflightStatus? preflight,
    bool? isTestingAudio,
    bool? isExporting,
    String? statusMessage,
    bool clearStatusMessage = false,
  }) {
    return SettingsState(
      settings: settings ?? this.settings,
      preflight: preflight ?? this.preflight,
      isTestingAudio: isTestingAudio ?? this.isTestingAudio,
      isExporting: isExporting ?? this.isExporting,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
    );
  }

  @override
  List<Object?> get props => [
        settings,
        preflight,
        isTestingAudio,
        isExporting,
        statusMessage,
      ];
}

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  final SettingsRepository _settingsRepo;
  final NativeTelephonyRepository _nativeRepo;
  final ExportDataUseCase _exportUseCase;

  StreamSubscription<Map<String, dynamic>>? _hwSub;
  StreamSubscription<Map<String, dynamic>>? _previewSub;

  SettingsBloc({
    required this._settingsRepo,
    required this._nativeRepo,
    required this._exportUseCase,
  }) : super(const SettingsState()) {
    on<LoadSettingsAndPreflight>(_onLoad);
    on<RefreshPreflight>(_onRefreshPreflight);
    on<RequestAllPermissionsEvent>(_onRequestPermissions);
    on<RequestDefaultDialerRoleEvent>(_onRequestDialerRole);
    on<RequestBatteryOptimizationEvent>(_onRequestBatteryOpt);
    on<UpdateSettingsEvent>(_onUpdateSettings);
    on<ToggleLiveMuteEvent>(_onToggleLiveMute);
    on<TestLoopbackAudioEvent>(_onTestLoopbackAudio);
    on<StopTestAudioEvent>(_onStopTestAudio);
    on<ExportCampaignReportEvent>(_onExportCampaignReport);
    on<ExportAllCallLogsEvent>(_onExportAllLogs);
    on<ExportCatalogBackupEvent>(_onExportCatalog);
    on<ExportBundleZipEvent>(_onExportBundle);
    on<ClearSettingsMessage>(_onClearMessage);
    on<_HardwareStateUpdated>(_onHardwareUpdated);
    on<_TestAudioFinished>(_onTestAudioFinished);

    _hwSub = _nativeRepo.audioHardwareEvents.listen((map) {
      add(_HardwareStateUpdated(
        map['wiredLoopbackConnected'] as bool? ?? false,
        map['deviceName'] as String?,
      ));
    });

    _previewSub = _nativeRepo.previewEvents.listen((map) {
      final type = map['eventType'] as String?;
      if (type == 'preview_done' || type == 'preview_error') {
        add(const _TestAudioFinished());
      }
    });
  }

  Future<void> _onLoad(
    LoadSettingsAndPreflight event,
    Emitter<SettingsState> emit,
  ) async {
    final settings = _settingsRepo.getSettings();
    emit(state.copyWith(settings: settings));
    try {
      final preflight = await _nativeRepo.getPreflightStatus();
      emit(state.copyWith(preflight: preflight));
    } catch (_) {}
  }

  Future<void> _onRefreshPreflight(
    RefreshPreflight event,
    Emitter<SettingsState> emit,
  ) async {
    try {
      final preflight = await _nativeRepo.getPreflightStatus();
      emit(state.copyWith(preflight: preflight));
    } catch (_) {}
  }

  Future<void> _onRequestPermissions(
    RequestAllPermissionsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    try {
      final preflight = await _nativeRepo.requestAllPermissions();
      emit(state.copyWith(preflight: preflight));
    } catch (_) {}
  }

  Future<void> _onRequestDialerRole(
    RequestDefaultDialerRoleEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await _nativeRepo.requestDefaultDialerRole();
    final preflight = await _nativeRepo.getPreflightStatus();
    emit(state.copyWith(preflight: preflight));
  }

  Future<void> _onRequestBatteryOpt(
    RequestBatteryOptimizationEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await _nativeRepo.requestIgnoreBatteryOptimizations();
    final preflight = await _nativeRepo.getPreflightStatus();
    emit(state.copyWith(preflight: preflight));
  }

  Future<void> _onUpdateSettings(
    UpdateSettingsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await _settingsRepo.saveSettings(event.settings);
    emit(state.copyWith(settings: event.settings));
    try {
      await _nativeRepo.updateLiveSettings(
        audioMode: event.settings.audioInjectionMode,
        playbackGain: event.settings.calibratedGainPercent,
        hangupDelayMs: event.settings.hangupDelayMs,
        maxRingTimeoutSeconds: event.settings.maxRingTimeoutSeconds,
        muted: event.settings.isMutedByDefault,
      );
    } catch (_) {}
  }

  Future<void> _onToggleLiveMute(
    ToggleLiveMuteEvent event,
    Emitter<SettingsState> emit,
  ) async {
    final nextMuted = !state.settings.isMutedByDefault;
    final updated = state.settings.copyWith(isMutedByDefault: nextMuted);
    await _settingsRepo.saveSettings(updated);
    emit(state.copyWith(settings: updated));
    try {
      await _nativeRepo.updateLiveSettings(muted: nextMuted);
    } catch (_) {}
  }

  Future<void> _onTestLoopbackAudio(
    TestLoopbackAudioEvent event,
    Emitter<SettingsState> emit,
  ) async {
    if (state.isTestingAudio) {
      await _nativeRepo.stopPreviewAudio();
      emit(state.copyWith(isTestingAudio: false));
      return;
    }
    emit(state.copyWith(isTestingAudio: true));
    await _nativeRepo.testLoopbackAudio(
      filePath: event.filePath,
      mode: state.settings.audioInjectionMode,
      gainPercent: state.settings.calibratedGainPercent,
    );
  }

  Future<void> _onStopTestAudio(
    StopTestAudioEvent event,
    Emitter<SettingsState> emit,
  ) async {
    await _nativeRepo.stopPreviewAudio();
    emit(state.copyWith(isTestingAudio: false));
  }

  Future<void> _onExportCampaignReport(
    ExportCampaignReportEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(isExporting: true, clearStatusMessage: true));
    try {
      await _exportUseCase.shareCampaignReport(event.campaign);
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Campaign report exported.',
      ));
    } catch (e) {
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Export failed: $e',
      ));
    }
  }

  Future<void> _onExportAllLogs(
    ExportAllCallLogsEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(isExporting: true, clearStatusMessage: true));
    try {
      await _exportUseCase.shareAllCallLogs();
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'All call logs exported.',
      ));
    } catch (e) {
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Export failed: $e',
      ));
    }
  }

  Future<void> _onExportCatalog(
    ExportCatalogBackupEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(isExporting: true, clearStatusMessage: true));
    try {
      await _exportUseCase.shareCatalogBackup();
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Catalog backup exported.',
      ));
    } catch (e) {
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Export failed: $e',
      ));
    }
  }

  Future<void> _onExportBundle(
    ExportBundleZipEvent event,
    Emitter<SettingsState> emit,
  ) async {
    emit(state.copyWith(isExporting: true, clearStatusMessage: true));
    try {
      await _exportUseCase.shareFullBundleZip(
        focusCampaign: event.focusCampaign,
      );
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'ZIP export bundle ready.',
      ));
    } catch (e) {
      emit(state.copyWith(
        isExporting: false,
        statusMessage: 'Export failed: $e',
      ));
    }
  }

  void _onClearMessage(
    ClearSettingsMessage event,
    Emitter<SettingsState> emit,
  ) {
    emit(state.copyWith(clearStatusMessage: true));
  }

  void _onHardwareUpdated(
    _HardwareStateUpdated event,
    Emitter<SettingsState> emit,
  ) {
    emit(state.copyWith(
      preflight: PreflightStatus(
        isDefaultDialer: state.preflight.isDefaultDialer,
        hasRequiredPermissions: state.preflight.hasRequiredPermissions,
        missingPermissions: state.preflight.missingPermissions,
        isIgnoringBatteryOptimizations:
            state.preflight.isIgnoringBatteryOptimizations,
        wiredLoopbackConnected: event.wiredConnected,
        audioDeviceName: event.deviceName,
        simSlots: state.preflight.simSlots,
      ),
    ));
  }

  void _onTestAudioFinished(
    _TestAudioFinished event,
    Emitter<SettingsState> emit,
  ) {
    if (state.isTestingAudio) {
      emit(state.copyWith(isTestingAudio: false));
    }
  }

  @override
  Future<void> close() async {
    await _hwSub?.cancel();
    await _previewSub?.cancel();
    return super.close();
  }
}
