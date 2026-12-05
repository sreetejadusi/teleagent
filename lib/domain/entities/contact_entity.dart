import 'package:equatable/equatable.dart';

class ContactEntity extends Equatable {
  final String id;
  final String name;
  final String phoneNumber;
  final String normalizedPhone;
  final List<String> tags;
  final String notes;
  final bool isDnc;
  final int callHistoryCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ContactEntity({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.normalizedPhone,
    this.tags = const [],
    this.notes = '',
    this.isDnc = false,
    this.callHistoryCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  String get displayName => name.trim().isNotEmpty ? name.trim() : phoneNumber;

  ContactEntity copyWith({
    String? id,
    String? name,
    String? phoneNumber,
    String? normalizedPhone,
    List<String>? tags,
    String? notes,
    bool? isDnc,
    int? callHistoryCount,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ContactEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      normalizedPhone: normalizedPhone ?? this.normalizedPhone,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      isDnc: isDnc ?? this.isDnc,
      callHistoryCount: callHistoryCount ?? this.callHistoryCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        phoneNumber,
        normalizedPhone,
        tags,
        notes,
        isDnc,
        callHistoryCount,
        createdAt,
        updatedAt,
      ];
}
