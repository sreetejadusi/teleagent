import '../entities/app_settings_entity.dart';
import '../entities/campaign_entity.dart';
import '../entities/contact_entity.dart';
import '../entities/native_campaign_event.dart';
import '../entities/preflight_status.dart';
import '../entities/sim_slot_entity.dart';

abstract class NativeTelephonyRepository {
  Stream<LiveCampaignSnapshot> get campaignEvents;
  Stream<Map<String, dynamic>> get recordingAmplitudeEvents;
  Stream<Map<String, dynamic>> get previewEvents;
  Stream<Map<String, dynamic>> get audioHardwareEvents;
  Stream<String> get openCampaignEvents;

  Future<PreflightStatus> getPreflightStatus();
  Future<PreflightStatus> requestAllPermissions();
  Future<bool> requestDefaultDialerRole();
  Future<bool> requestIgnoreBatteryOptimizations();
  Future<List<SimSlotEntity>> getSimSlots();

  Future<void> startCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  });

  Future<void> pauseCampaign({String reason = 'Paused by User'});

  Future<void> resumeCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  });

  Future<void> stopCampaign();

  Future<void> updateLiveSettings({
    AudioInjectionMode? audioMode,
    int? playbackGain,
    int? hangupDelayMs,
    int? maxRingTimeoutSeconds,
    bool? muted,
  });

  Future<NativeReconciliationResult> reconcileNativeState();
  Future<void> ackSyncedLogs(List<String> logIds);
  Future<void> clearNativeSnapshot();

  Future<String> startMicRecording(String name);
  Future<({String? filePath, int durationMs})> stopMicRecording();
  Future<void> cancelMicRecording();

  Future<({String filePath, int durationMs})> copyAudioToInternal(
    String sourcePath, {
    String? displayName,
  });
  Future<int> getAudioDurationMs(String filePath);

  Future<void> playPreviewAudio(String filePath, {int gainPercent = 85});
  Future<void> testLoopbackAudio({
    String? filePath,
    required AudioInjectionMode mode,
    required int gainPercent,
  });
  Future<void> stopPreviewAudio();
}
