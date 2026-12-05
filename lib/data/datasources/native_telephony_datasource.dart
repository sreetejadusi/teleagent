import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_settings_entity.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/entities/campaign_log_entity.dart';
import '../../domain/entities/contact_entity.dart';
import '../../domain/entities/native_campaign_event.dart';
import '../../domain/entities/preflight_status.dart';
import '../../domain/entities/sim_slot_entity.dart';

class NativeTelephonyDataSource {
  final MethodChannel _methodChannel =
      const MethodChannel(AppConstants.methodChannel);
  final EventChannel _eventChannel =
      const EventChannel(AppConstants.eventChannel);

  Stream<Map<dynamic, dynamic>>? _broadcastEvents;

  Stream<Map<dynamic, dynamic>> get _rawEvents {
    _broadcastEvents ??= _eventChannel
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .cast<Map<dynamic, dynamic>>()
        .asBroadcastStream();
    return _broadcastEvents!;
  }

  Stream<LiveCampaignSnapshot> get campaignEvents => _rawEvents
      .where((e) => e['eventType'] == 'campaign_state')
      .map(LiveCampaignSnapshot.fromMap);

  Stream<Map<String, dynamic>> get recordingAmplitudeEvents => _rawEvents
      .where((e) => e['eventType'] == 'recording_amplitude')
      .map((e) => Map<String, dynamic>.from(e));

  Stream<Map<String, dynamic>> get previewEvents => _rawEvents
      .where((e) =>
          e['eventType'] == 'preview_progress' ||
          e['eventType'] == 'preview_done' ||
          e['eventType'] == 'preview_error')
      .map((e) => Map<String, dynamic>.from(e));

  Stream<Map<String, dynamic>> get audioHardwareEvents => _rawEvents
      .where((e) => e['eventType'] == 'audio_hardware')
      .map((e) => Map<String, dynamic>.from(e));

  Stream<String> get openCampaignEvents => _rawEvents
      .where((e) => e['eventType'] == 'open_campaign')
      .map((e) => e['campaignId'] as String? ?? '')
      .where((id) => id.isNotEmpty);

  Future<PreflightStatus> getPreflightStatus() async {
    final map = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'getPreflightStatus',
    );
    if (map == null) return const PreflightStatus.empty();
    return PreflightStatus.fromMap(map);
  }

  Future<PreflightStatus> requestAllPermissions() async {
    final map = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'requestAllPermissions',
    );
    if (map == null) return const PreflightStatus.empty();
    return PreflightStatus.fromMap(map);
  }

  Future<bool> requestDefaultDialerRole() async {
    final res = await _methodChannel.invokeMethod<bool>('requestDefaultDialerRole');
    return res ?? false;
  }

  Future<bool> requestIgnoreBatteryOptimizations() async {
    final res = await _methodChannel.invokeMethod<bool>(
      'requestIgnoreBatteryOptimizations',
    );
    return res ?? false;
  }

  Future<List<SimSlotEntity>> getSimSlots() async {
    final list = await _methodChannel.invokeListMethod<dynamic>('getSimSlots');
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => SimSlotEntity.fromMap(e))
        .toList();
  }

  Future<void> startCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  }) async {
    await _methodChannel.invokeMethod<bool>(
      'startCampaign',
      _buildCampaignPayload(campaign, queueContacts, settings),
    );
  }

  Future<void> pauseCampaign({String reason = 'Paused by User'}) async {
    await _methodChannel.invokeMethod<bool>(
      'pauseCampaign',
      {'reason': reason},
    );
  }

  Future<void> resumeCampaign({
    required CampaignEntity campaign,
    required List<ContactEntity> queueContacts,
    required AppSettingsEntity settings,
  }) async {
    await _methodChannel.invokeMethod<bool>(
      'resumeCampaign',
      _buildCampaignPayload(campaign, queueContacts, settings),
    );
  }

  Future<void> stopCampaign() async {
    await _methodChannel.invokeMethod<bool>('stopCampaign');
  }

  Future<void> updateLiveSettings({
    AudioInjectionMode? audioMode,
    int? playbackGain,
    int? hangupDelayMs,
    int? maxRingTimeoutSeconds,
    bool? muted,
  }) async {
    await _methodChannel.invokeMethod<bool>('updateLiveSettings', {
      'audioMode': ?audioMode?.wireValue,
      'playbackGain': ?playbackGain,
      'hangupDelayMs': ?hangupDelayMs,
      if (maxRingTimeoutSeconds != null)
        'maxRingTimeoutMs': maxRingTimeoutSeconds * 1000,
      'muted': ?muted,
    });
  }

  Future<NativeReconciliationResult> reconcileNativeState() async {
    final map = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'reconcileNativeState',
    );
    if (map == null) return const NativeReconciliationResult();

    final rawSnap = map['snapshot'] as Map<dynamic, dynamic>?;
    final rawLogs = (map['pendingLogs'] as List?) ?? const [];
    final serviceRunning = map['serviceRunning'] as bool? ?? false;

    final logs = rawLogs.whereType<Map>().map((l) {
      return CampaignLogEntity(
        id: l['id'] as String? ?? '',
        campaignId: l['campaignId'] as String? ?? '',
        contactId: l['contactId'] as String? ?? '',
        contactName: l['contactName'] as String? ?? '',
        phoneNumber: l['phoneNumber'] as String? ?? '',
        ringDurationMs: (l['ringDurationMs'] as num?)?.toInt() ?? 0,
        talkDurationMs: (l['talkDurationMs'] as num?)?.toInt() ?? 0,
        recordingDurationMs: (l['recordingDurationMs'] as num?)?.toInt() ?? 0,
        listenPercentage: (l['listenPercentage'] as num?)?.toDouble() ?? 0.0,
        outcome: CallOutcome.fromWire(l['outcome'] as String? ?? 'FAILED'),
        simSlotUsed: (l['simSlotUsed'] as num?)?.toInt() ?? 0,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          (l['timestampMs'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }).toList();

    return NativeReconciliationResult(
      snapshot:
          rawSnap != null ? LiveCampaignSnapshot.fromMap(rawSnap) : null,
      pendingLogs: logs,
      serviceRunning: serviceRunning,
    );
  }

  Future<void> ackSyncedLogs(List<String> logIds) async {
    if (logIds.isEmpty) return;
    await _methodChannel.invokeMethod<bool>('ackSyncedLogs', {'ids': logIds});
  }

  Future<void> clearNativeSnapshot() async {
    await _methodChannel.invokeMethod<bool>('clearNativeSnapshot');
  }

  Future<String> startMicRecording(String name) async {
    final path = await _methodChannel.invokeMethod<String>(
      'startMicRecording',
      {'name': name},
    );
    return path ?? '';
  }

  Future<({String? filePath, int durationMs})> stopMicRecording() async {
    final map = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'stopMicRecording',
    );
    return (
      filePath: map?['filePath'] as String?,
      durationMs: (map?['durationMs'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> cancelMicRecording() async {
    await _methodChannel.invokeMethod<bool>('cancelMicRecording');
  }

  Future<({String filePath, int durationMs})> copyAudioToInternal(
    String sourcePath, {
    String? displayName,
  }) async {
    final map = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'copyAudioToInternal',
      {
        'sourcePath': sourcePath,
        'displayName': displayName,
      },
    );
    return (
      filePath: map?['filePath'] as String? ?? sourcePath,
      durationMs: (map?['durationMs'] as num?)?.toInt() ?? 0,
    );
  }

  Future<int> getAudioDurationMs(String filePath) async {
    final res = await _methodChannel.invokeMethod<num>(
      'getAudioDurationMs',
      {'filePath': filePath},
    );
    return res?.toInt() ?? 0;
  }

  Future<void> playPreviewAudio(String filePath, {int gainPercent = 85}) async {
    await _methodChannel.invokeMethod<bool>('playPreviewAudio', {
      'filePath': filePath,
      'gainPercent': gainPercent,
    });
  }

  Future<void> testLoopbackAudio({
    String? filePath,
    required AudioInjectionMode mode,
    required int gainPercent,
  }) async {
    await _methodChannel.invokeMethod<bool>('testLoopbackClarity', {
      'filePath': filePath,
      'audioMode': mode.wireValue,
      'gainPercent': gainPercent,
    });
  }

  Future<void> stopPreviewAudio() async {
    await _methodChannel.invokeMethod<bool>('stopPreviewAudio');
  }

  Map<String, dynamic> _buildCampaignPayload(
    CampaignEntity campaign,
    List<ContactEntity> queueContacts,
    AppSettingsEntity settings,
  ) {
    return {
      'campaignId': campaign.id,
      'campaignName': campaign.name,
      'status': campaign.status.wireValue,
      'subStatus': 'DIALING',
      'pauseReason': campaign.pauseReason,
      'currentQueueIndex': campaign.currentQueueIndex,
      'contactQueue': queueContacts
          .map((c) => {
                'contactId': c.id,
                'name': c.displayName,
                'phone': c.phoneNumber,
              })
          .toList(),
      'recordingId': campaign.recordingId,
      'recordingPath': campaign.recordingPath,
      'recordingDurationMs': campaign.recordingDurationMs,
      'simSlotIndex': campaign.simSlotIndex,
      'phoneAccountHandleId': campaign.phoneAccountHandleId,
      'cooldownSeconds': campaign.cooldownSeconds,
      'audioMode': settings.audioInjectionMode.wireValue,
      'playbackGain': settings.calibratedGainPercent,
      'hangupDelayMs': settings.hangupDelayMs,
      'maxRingTimeoutMs': settings.maxRingTimeoutSeconds * 1000,
      'muted': settings.isMutedByDefault,
      'cooldownRemainingSeconds': 0,
      'playedMs': 0,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }
}
