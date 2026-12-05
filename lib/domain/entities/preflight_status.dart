import 'package:equatable/equatable.dart';
import 'sim_slot_entity.dart';

class PreflightStatus extends Equatable {
  final bool isDefaultDialer;
  final bool hasRequiredPermissions;
  final List<String> missingPermissions;
  final bool isIgnoringBatteryOptimizations;
  final bool wiredLoopbackConnected;
  final String? audioDeviceName;
  final List<SimSlotEntity> simSlots;

  const PreflightStatus({
    required this.isDefaultDialer,
    required this.hasRequiredPermissions,
    required this.missingPermissions,
    required this.isIgnoringBatteryOptimizations,
    required this.wiredLoopbackConnected,
    this.audioDeviceName,
    required this.simSlots,
  });

  const PreflightStatus.empty()
      : isDefaultDialer = false,
        hasRequiredPermissions = false,
        missingPermissions = const [],
        isIgnoringBatteryOptimizations = false,
        wiredLoopbackConnected = false,
        audioDeviceName = null,
        simSlots = const [];

  factory PreflightStatus.fromMap(Map<dynamic, dynamic> map) {
    final simsRaw = (map['simSlots'] as List?) ?? const [];
    final missingRaw = (map['missingPermissions'] as List?) ?? const [];
    return PreflightStatus(
      isDefaultDialer: map['isDefaultDialer'] as bool? ?? false,
      hasRequiredPermissions: map['hasRequiredPermissions'] as bool? ?? false,
      missingPermissions: missingRaw.map((e) => e.toString()).toList(),
      isIgnoringBatteryOptimizations:
          map['isIgnoringBatteryOptimizations'] as bool? ?? false,
      wiredLoopbackConnected: map['wiredLoopbackConnected'] as bool? ?? false,
      audioDeviceName: map['audioDeviceName'] as String?,
      simSlots: simsRaw
          .whereType<Map>()
          .map((e) => SimSlotEntity.fromMap(e))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [
        isDefaultDialer,
        hasRequiredPermissions,
        missingPermissions,
        isIgnoringBatteryOptimizations,
        wiredLoopbackConnected,
        audioDeviceName,
        simSlots,
      ];
}
