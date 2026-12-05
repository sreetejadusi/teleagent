import 'package:equatable/equatable.dart';

enum RecordingSource { mic, imported }

class RecordingEntity extends Equatable {
  final String id;
  final String title;
  final String filePath;
  final int durationMs;
  final RecordingSource source;
  final DateTime createdAt;
  final DateTime lastUsedAt;

  const RecordingEntity({
    required this.id,
    required this.title,
    required this.filePath,
    required this.durationMs,
    required this.source,
    required this.createdAt,
    required this.lastUsedAt,
  });

  double get durationSeconds => durationMs / 1000.0;

  RecordingEntity copyWith({
    String? id,
    String? title,
    String? filePath,
    int? durationMs,
    RecordingSource? source,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) {
    return RecordingEntity(
      id: id ?? this.id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      durationMs: durationMs ?? this.durationMs,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        filePath,
        durationMs,
        source,
        createdAt,
        lastUsedAt,
      ];
}
