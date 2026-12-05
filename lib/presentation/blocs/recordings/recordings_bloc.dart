import 'dart:async';
import 'dart:io';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import '../../../domain/entities/recording_entity.dart';
import '../../../domain/repositories/native_telephony_repository.dart';
import '../../../domain/repositories/recordings_repository.dart';

sealed class RecordingsEvent extends Equatable {
  const RecordingsEvent();
  @override
  List<Object?> get props => [];
}

class LoadRecordings extends RecordingsEvent {
  const LoadRecordings();
}

class StartMicRecording extends RecordingsEvent {
  final String title;
  const StartMicRecording(this.title);
  @override
  List<Object?> get props => [title];
}

class StopMicRecording extends RecordingsEvent {
  final String title;
  const StopMicRecording(this.title);
  @override
  List<Object?> get props => [title];
}

class CancelMicRecording extends RecordingsEvent {
  const CancelMicRecording();
}

class ImportAudioClip extends RecordingsEvent {
  final String sourcePath;
  final String title;
  const ImportAudioClip({required this.sourcePath, required this.title});
  @override
  List<Object?> get props => [sourcePath, title];
}

class PlayRecordingPreview extends RecordingsEvent {
  final RecordingEntity recording;
  const PlayRecordingPreview(this.recording);
  @override
  List<Object?> get props => [recording];
}

class StopRecordingPreview extends RecordingsEvent {
  const StopRecordingPreview();
}

class DeleteRecordingClip extends RecordingsEvent {
  final String id;
  const DeleteRecordingClip(this.id);
  @override
  List<Object?> get props => [id];
}

class RenameRecordingClip extends RecordingsEvent {
  final String id;
  final String newTitle;
  const RenameRecordingClip({required this.id, required this.newTitle});
  @override
  List<Object?> get props => [id, newTitle];
}

class _AmplitudeUpdated extends RecordingsEvent {
  final double amplitude;
  final int elapsedMs;
  const _AmplitudeUpdated(this.amplitude, this.elapsedMs);
  @override
  List<Object?> get props => [amplitude, elapsedMs];
}

class _PreviewTick extends RecordingsEvent {
  final int playedMs;
  final int totalMs;
  final bool done;
  const _PreviewTick(this.playedMs, this.totalMs, {this.done = false});
  @override
  List<Object?> get props => [playedMs, totalMs, done];
}

class RecordingsState extends Equatable {
  final List<RecordingEntity> recordings;
  final bool isRecording;
  final int recordingElapsedMs;
  final List<double> waveformBars;
  final String? playingRecordingId;
  final int previewPlayedMs;
  final int previewTotalMs;
  final String? errorMessage;

  const RecordingsState({
    this.recordings = const [],
    this.isRecording = false,
    this.recordingElapsedMs = 0,
    this.waveformBars = const [],
    this.playingRecordingId,
    this.previewPlayedMs = 0,
    this.previewTotalMs = 0,
    this.errorMessage,
  });

  RecordingsState copyWith({
    List<RecordingEntity>? recordings,
    bool? isRecording,
    int? recordingElapsedMs,
    List<double>? waveformBars,
    String? playingRecordingId,
    bool clearPlayingRecording = false,
    int? previewPlayedMs,
    int? previewTotalMs,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RecordingsState(
      recordings: recordings ?? this.recordings,
      isRecording: isRecording ?? this.isRecording,
      recordingElapsedMs: recordingElapsedMs ?? this.recordingElapsedMs,
      waveformBars: waveformBars ?? this.waveformBars,
      playingRecordingId: clearPlayingRecording
          ? null
          : (playingRecordingId ?? this.playingRecordingId),
      previewPlayedMs: previewPlayedMs ?? this.previewPlayedMs,
      previewTotalMs: previewTotalMs ?? this.previewTotalMs,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        recordings,
        isRecording,
        recordingElapsedMs,
        waveformBars,
        playingRecordingId,
        previewPlayedMs,
        previewTotalMs,
        errorMessage,
      ];
}

class RecordingsBloc extends Bloc<RecordingsEvent, RecordingsState> {
  final RecordingsRepository _repository;
  final NativeTelephonyRepository _nativeRepo;
  final Uuid _uuid;

  StreamSubscription<Map<String, dynamic>>? _ampSub;
  StreamSubscription<Map<String, dynamic>>? _previewSub;

  RecordingsBloc({
    required this._repository,
    required this._nativeRepo,
    Uuid? uuid,
  })  : _uuid = uuid ?? const Uuid(),
        super(const RecordingsState()) {
    on<LoadRecordings>(_onLoad);
    on<StartMicRecording>(_onStartRecording);
    on<StopMicRecording>(_onStopRecording);
    on<CancelMicRecording>(_onCancelRecording);
    on<ImportAudioClip>(_onImportClip);
    on<PlayRecordingPreview>(_onPlayPreview);
    on<StopRecordingPreview>(_onStopPreview);
    on<DeleteRecordingClip>(_onDelete);
    on<RenameRecordingClip>(_onRename);
    on<_AmplitudeUpdated>(_onAmplitudeUpdated);
    on<_PreviewTick>(_onPreviewTick);

    _ampSub = _nativeRepo.recordingAmplitudeEvents.listen((event) {
      final amp = (event['amplitude'] as num?)?.toDouble() ?? 0.0;
      final elapsed = (event['elapsedMs'] as num?)?.toInt() ?? 0;
      add(_AmplitudeUpdated(amp, elapsed));
    });

    _previewSub = _nativeRepo.previewEvents.listen((event) {
      final type = event['eventType'] as String?;
      if (type == 'preview_progress') {
        final played = (event['playedMs'] as num?)?.toInt() ?? 0;
        final total = (event['totalMs'] as num?)?.toInt() ?? 0;
        add(_PreviewTick(played, total));
      } else if (type == 'preview_done' || type == 'preview_error') {
        add(const _PreviewTick(0, 0, done: true));
      }
    });
  }

  void _onLoad(LoadRecordings event, Emitter<RecordingsState> emit) {
    emit(state.copyWith(
      recordings: _repository.getAllRecentFirst(),
      clearError: true,
    ));
  }

  Future<void> _onStartRecording(
    StartMicRecording event,
    Emitter<RecordingsState> emit,
  ) async {
    try {
      await _nativeRepo.stopPreviewAudio();
      await _nativeRepo.startMicRecording(event.title);
      emit(state.copyWith(
        isRecording: true,
        recordingElapsedMs: 0,
        waveformBars: const [],
        clearPlayingRecording: true,
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
  }

  Future<void> _onStopRecording(
    StopMicRecording event,
    Emitter<RecordingsState> emit,
  ) async {
    final res = await _nativeRepo.stopMicRecording();
    if (res.filePath == null || res.filePath!.isEmpty) {
      emit(state.copyWith(
        isRecording: false,
        errorMessage: 'Recording failed or was too short.',
      ));
      return;
    }

    final now = DateTime.now();
    final title = event.title.trim().isNotEmpty
        ? event.title.trim()
        : 'Voice Note ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final entity = RecordingEntity(
      id: _uuid.v4(),
      title: title,
      filePath: res.filePath!,
      durationMs: res.durationMs,
      source: RecordingSource.mic,
      createdAt: now,
      lastUsedAt: now,
    );
    await _repository.save(entity);
    emit(state.copyWith(
      isRecording: false,
      recordingElapsedMs: 0,
      recordings: _repository.getAllRecentFirst(),
      clearError: true,
    ));
  }

  Future<void> _onCancelRecording(
    CancelMicRecording event,
    Emitter<RecordingsState> emit,
  ) async {
    await _nativeRepo.cancelMicRecording();
    emit(state.copyWith(
      isRecording: false,
      recordingElapsedMs: 0,
      waveformBars: const [],
    ));
  }

  Future<void> _onImportClip(
    ImportAudioClip event,
    Emitter<RecordingsState> emit,
  ) async {
    try {
      final copied = await _nativeRepo.copyAudioToInternal(
        event.sourcePath,
        displayName: event.title,
      );
      final now = DateTime.now();
      final entity = RecordingEntity(
        id: _uuid.v4(),
        title: event.title,
        filePath: copied.filePath,
        durationMs: copied.durationMs,
        source: RecordingSource.imported,
        createdAt: now,
        lastUsedAt: now,
      );
      await _repository.save(entity);
      emit(state.copyWith(
        recordings: _repository.getAllRecentFirst(),
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Failed to import audio: $e'));
    }
  }

  Future<void> _onPlayPreview(
    PlayRecordingPreview event,
    Emitter<RecordingsState> emit,
  ) async {
    if (state.playingRecordingId == event.recording.id) {
      await _nativeRepo.stopPreviewAudio();
      emit(state.copyWith(
        clearPlayingRecording: true,
        previewPlayedMs: 0,
        previewTotalMs: 0,
      ));
      return;
    }

    emit(state.copyWith(
      playingRecordingId: event.recording.id,
      previewPlayedMs: 0,
      previewTotalMs: event.recording.durationMs,
      clearError: true,
    ));
    await _nativeRepo.playPreviewAudio(event.recording.filePath);
  }

  Future<void> _onStopPreview(
    StopRecordingPreview event,
    Emitter<RecordingsState> emit,
  ) async {
    await _nativeRepo.stopPreviewAudio();
    emit(state.copyWith(
      clearPlayingRecording: true,
      previewPlayedMs: 0,
      previewTotalMs: 0,
    ));
  }

  Future<void> _onDelete(
    DeleteRecordingClip event,
    Emitter<RecordingsState> emit,
  ) async {
    if (state.playingRecordingId == event.id) {
      await _nativeRepo.stopPreviewAudio();
    }
    final existing = _repository.getById(event.id);
    await _repository.delete(event.id);
    if (existing != null &&
        existing.filePath.contains('teleagent_recordings')) {
      try {
        final f = File(existing.filePath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
    emit(state.copyWith(
      recordings: _repository.getAllRecentFirst(),
      clearPlayingRecording: state.playingRecordingId == event.id,
    ));
  }

  Future<void> _onRename(
    RenameRecordingClip event,
    Emitter<RecordingsState> emit,
  ) async {
    final clean = event.newTitle.trim();
    if (clean.isEmpty) return;
    await _repository.rename(event.id, clean);
    emit(state.copyWith(recordings: _repository.getAllRecentFirst()));
  }

  void _onAmplitudeUpdated(
    _AmplitudeUpdated event,
    Emitter<RecordingsState> emit,
  ) {
    if (!state.isRecording) return;
    final nextBars = [...state.waveformBars, event.amplitude];
    if (nextBars.length > 36) {
      nextBars.removeRange(0, nextBars.length - 36);
    }
    emit(state.copyWith(
      recordingElapsedMs: event.elapsedMs,
      waveformBars: nextBars,
    ));
  }

  void _onPreviewTick(_PreviewTick event, Emitter<RecordingsState> emit) {
    if (event.done) {
      emit(state.copyWith(
        clearPlayingRecording: true,
        previewPlayedMs: 0,
        previewTotalMs: 0,
      ));
    } else if (state.playingRecordingId != null) {
      emit(state.copyWith(
        previewPlayedMs: event.playedMs,
        previewTotalMs: event.totalMs > 0 ? event.totalMs : state.previewTotalMs,
      ));
    }
  }

  @override
  Future<void> close() async {
    await _ampSub?.cancel();
    await _previewSub?.cancel();
    return super.close();
  }
}
