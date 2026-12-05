import 'package:equatable/equatable.dart';

class SimSlotEntity extends Equatable {
  final int subscriptionId;
  final int slotIndex;
  final String displayName;
  final String carrierName;
  final String number;
  final String? phoneAccountHandleId;

  const SimSlotEntity({
    required this.subscriptionId,
    required this.slotIndex,
    required this.displayName,
    required this.carrierName,
    required this.number,
    this.phoneAccountHandleId,
  });

  String get title => 'SIM ${slotIndex + 1} • $carrierName';

  factory SimSlotEntity.fromMap(Map<dynamic, dynamic> map) {
    return SimSlotEntity(
      subscriptionId: (map['subscriptionId'] as num?)?.toInt() ?? 0,
      slotIndex: (map['slotIndex'] as num?)?.toInt() ?? 0,
      displayName: (map['displayName'] as String?) ?? 'SIM',
      carrierName: (map['carrierName'] as String?) ?? 'SIM',
      number: (map['number'] as String?) ?? '',
      phoneAccountHandleId: map['phoneAccountHandleId'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        subscriptionId,
        slotIndex,
        displayName,
        carrierName,
        number,
        phoneAccountHandleId,
      ];
}
