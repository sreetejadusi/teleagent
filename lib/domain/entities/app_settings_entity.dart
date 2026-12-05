import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';

enum AudioInjectionMode {
  wiredLoopback,
  speakerphone;

  String get wireValue {
    switch (this) {
      case AudioInjectionMode.wiredLoopback:
        return 'WIRED_LOOPBACK';
      case AudioInjectionMode.speakerphone:
        return 'SPEAKERPHONE';
    }
  }

  String get label {
    switch (this) {
      case AudioInjectionMode.wiredLoopback:
        return 'Wired TRRS Loopback';
      case AudioInjectionMode.speakerphone:
        return 'Acoustic Speakerphone';
    }
  }

  static AudioInjectionMode fromWire(String value) {
    return value.toUpperCase() == 'SPEAKERPHONE'
        ? AudioInjectionMode.speakerphone
        : AudioInjectionMode.wiredLoopback;
  }
}

class AppSettingsEntity extends Equatable {
  final int defaultSimSlot;
  final int defaultCooldownSeconds;
  final AudioInjectionMode audioInjectionMode;
  final int calibratedGainPercent;
  final int hangupDelayMs;
  final int maxRingTimeoutSeconds;
  final bool isMutedByDefault;
  final String? testRecordingId;

  const AppSettingsEntity({
    this.defaultSimSlot = 0,
    this.defaultCooldownSeconds = AppConstants.defaultCooldownSeconds,
    this.audioInjectionMode = AudioInjectionMode.wiredLoopback,
    this.calibratedGainPercent = AppConstants.defaultWiredGainPercent,
    this.hangupDelayMs = AppConstants.defaultHangupDelayMs,
    this.maxRingTimeoutSeconds = AppConstants.defaultMaxRingTimeoutSeconds,
    this.isMutedByDefault = true,
    this.testRecordingId,
  });

  AppSettingsEntity copyWith({
    int? defaultSimSlot,
    int? defaultCooldownSeconds,
    AudioInjectionMode? audioInjectionMode,
    int? calibratedGainPercent,
    int? hangupDelayMs,
    int? maxRingTimeoutSeconds,
    bool? isMutedByDefault,
    String? testRecordingId,
    bool clearTestRecordingId = false,
  }) {
    return AppSettingsEntity(
      defaultSimSlot: defaultSimSlot ?? this.defaultSimSlot,
      defaultCooldownSeconds: defaultCooldownSeconds ?? this.defaultCooldownSeconds,
      audioInjectionMode: audioInjectionMode ?? this.audioInjectionMode,
      calibratedGainPercent: calibratedGainPercent ?? this.calibratedGainPercent,
      hangupDelayMs: hangupDelayMs ?? this.hangupDelayMs,
      maxRingTimeoutSeconds: maxRingTimeoutSeconds ?? this.maxRingTimeoutSeconds,
      isMutedByDefault: isMutedByDefault ?? this.isMutedByDefault,
      testRecordingId:
          clearTestRecordingId ? null : (testRecordingId ?? this.testRecordingId),
    );
  }

  @override
  List<Object?> get props => [
        defaultSimSlot,
        defaultCooldownSeconds,
        audioInjectionMode,
        calibratedGainPercent,
        hangupDelayMs,
        maxRingTimeoutSeconds,
        isMutedByDefault,
        testRecordingId,
      ];
}
