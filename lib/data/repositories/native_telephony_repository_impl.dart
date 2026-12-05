import '../../domain/entities/app_settings_entity.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/contact_entity.dart';
import '../../domain/entities/native_campaign_event.dart';
import '../../domain/entities/preflight_status.dart';
import '../../domain/entities/sim_slot_entity.dart';
import '../../domain/repositories/native_telephony_repository.dart';
import '../datasources/native_telephony_datasource.dart';

class NativeTelephonyRepositoryImpl implements NativeTelephonyRepository {
  final NativeTelephonyDataSource _ds;

  NativeTelephonyRepositoryImpl(this._ds);

  @override
  Stream<LiveCampaignSnapshot> get campaignEvents => _ds.campaignEvents;

  @override
  Stream<Map<String, dynamic>> get recordingAmplitudeEvents =>
      _ds.recordingAmplitudeEvents;

  @override
  Stream<Map<String, dynamic>> get previewEvents => _ds.previewEvents;

  @override
  Stream<Map<String, dynamic>> get audioHardwareEvents =>
      _ds.audioHardwareEvents;

  @override
  Stream<String> get openCampaignEvents => _ds.openCampaignEvents;

  @override
  Future<PreflightStatus> getPreflightStatus() => _ds.getPreflightStatus();

  @override
  Future<PreflightStatus> requestAllPermissions() =>
      _ds.requestAllPermissions();

  @override
  Future<bool> requestDefaultDialerRole() => _ds.requestDefaultDialerRole();

  @override
  Future<bool> requestIgnoreBatteryOptimizations() =>
      _ds.requestIgnoreBatteryOptimizations();

  @override
  Future<List<SimSlotEntity>> getSimSlots() => _ds.getSimSlots();

  @override
  Future<void> startCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  }) =>
      _ds.startCampaign(
        campaign: campaign,
        queueContacts: queueContacts,
        settings: settings,
      );

  @override
  Future<void> pauseCampaign({String reason = 'Paused by User'}) =>
      _ds.pauseCampaign(reason: reason);

  @override
  Future<void> resumeCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  }) =>
      _ds.resumeCampaign(
        campaign: campaign,
        queueContacts: queueContacts,
        settings: settings,
      );

  @override
  Future<void> stopCampaign() => _ds.stopCampaign();

  @override
  Future<void> updateLiveSettings({
    AudioInjectionMode? audioMode,
    int? playbackGain,
    int? hangupDelayMs,
    int? maxRingTimeoutSeconds,
    bool? muted,
  }) =>
      _ds.updateLiveSettings(
        audioMode: audioMode,
        playbackGain: playbackGain,
        hangupDelayMs: hangupDelayMs,
        maxRingTimeoutSeconds: maxRingTimeoutSeconds,
        muted: muted,
      );

  @override
  Future<NativeReconciliationResult> reconcileNativeState() =>
      _ds.reconcileNativeState();

  @override
  Future<void> ackSyncedLogs(List<String> logIds) => _ds.ackSyncedLogs(logIds);

  @override
  Future<void> clearNativeSnapshot() => _ds.clearNativeSnapshot();

  @override
  Future<String> startMicRecording(String name) => _ds.startMicRecording(name);

  @override
  Future<({String? filePath, int durationMs})> stopMicRecording() =>
      _ds.stopMicRecording();

  @override
  Future<void> cancelMicRecording() => _ds.cancelMicRecording();

  @override
  Future<({String filePath, int durationMs})> copyAudioToInternal(
    String sourcePath, {
    String? displayName,
  }) =>
      _ds.copyAudioToInternal(sourcePath, displayName: displayName);

  @override
  Future<int> getAudioDurationMs(String filePath) =>
      _ds.getAudioDurationMs(filePath);

  @override
  Future<void> playPreviewAudio(String filePath, {int gainPercent = 85}) =>
      _ds.playPreviewAudio(filePath, gainPercent: gainPercent);

  @override
  Future<void> testLoopbackAudio({
    String? filePath,
    required AudioInjectionMode mode,
    required int gainPercent,
  }) =>
      _ds.testLoopbackAudio(
        filePath: filePath,
        mode: mode,
        gainPercent: gainPercent,
      );

  @override
  Future<void> stopPreviewAudio() => _ds.stopPreviewAudio();
}
