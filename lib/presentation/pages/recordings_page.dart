import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../blocs/recordings/recordings_bloc.dart';
import '../widgets/audio_recorder_sheet.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/recording_tile.dart';

class RecordingsPage extends StatelessWidget {
  const RecordingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RecordingsBloc, RecordingsState>(
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Voice Recordings'),
            actions: [
              IconButton(
                tooltip: 'Import Audio File',
                onPressed: () => _importAudio(context),
                icon: const Icon(Icons.audio_file_outlined),
              ),
            ],
          ),
          body: state.recordings.isEmpty
              ? EmptyStateView(
                  icon: Icons.mic_rounded,
                  title: 'No Voice Recordings Yet',
                  subtitle:
                      'Record your voice message in-app or import an .mp3 / .wav / .m4a / .ogg file. You can name, rename, preview, and delete clips anytime.',
                  actionLabel: 'Record Voice Clip',
                  onAction: () => _openRecorder(context),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: state.recordings.length,
                  itemBuilder: (context, idx) {
                    return RecordingTile(recording: state.recordings[idx]);
                  },
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openRecorder(context),
            icon: const Icon(Icons.mic_rounded),
            label: const Text(
              'Record Clip',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
      },
    );
  }

  void _openRecorder(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const AudioRecorderSheet(),
    );
  }

  Future<void> _importAudio(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'm4a', 'ogg', 'aac'],
    );
    final file = result?.files.firstOrNull;
    if (file == null || file.path == null || !context.mounted) return;

    final suggested = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final chosenName = await showNameAudioDialog(
      context,
      initialName: suggested,
    );
    if (chosenName == null || !context.mounted) return;

    context.read<RecordingsBloc>().add(
          ImportAudioClip(
            sourcePath: file.path!,
            title: chosenName,
          ),
        );
  }
}
