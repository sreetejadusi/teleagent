import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../domain/entities/recording_entity.dart';
import '../blocs/recordings/recordings_bloc.dart';

class RecordingTile extends StatelessWidget {
  final RecordingEntity recording;
  final bool selectable;
  final bool selected;
  final VoidCallback? onSelect;

  const RecordingTile({
    super.key,
    required this.recording,
    this.selectable = false,
    this.selected = false,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final recState = context.watch<RecordingsBloc>().state;
    final isPlaying = recState.playingRecordingId == recording.id;
    final progress = isPlaying && recState.previewTotalMs > 0
        ? (recState.previewPlayedMs / recState.previewTotalMs).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selectable && selected
              ? AppColors.primary
              : Theme.of(context).colorScheme.outlineVariant,
          width: selectable && selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: selectable
            ? onSelect
            : () => context
                .read<RecordingsBloc>()
                .add(PlayRecordingPreview(recording)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () => context
                        .read<RecordingsBloc>()
                        .add(PlayRecordingPreview(recording)),
                    icon: Icon(
                      isPlaying
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recording.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${DurationFormatter.mmssFromMs(recording.durationMs)} (${recording.durationSeconds.toStringAsFixed(1)}s) • ${recording.source == RecordingSource.mic ? 'Mic Recording' : 'Imported'}',
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rename Recording',
                    onPressed: () => _showRenameDialog(context),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Delete Recording',
                    onPressed: () => _confirmDelete(context),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: AppColors.danger,
                    ),
                  ),
                  if (selectable)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: selected
                            ? AppColors.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              if (isPlaying) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _AudioNameDialog(
        dialogTitle: 'Rename Recording',
        initialName: recording.title,
        hintText: 'Recording Name',
        allowFallbackEmpty: false,
      ),
    );
    if (result != null && result.isNotEmpty && context.mounted) {
      context.read<RecordingsBloc>().add(
            RenameRecordingClip(id: recording.id, newTitle: result),
          );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Voice Recording?'),
        content: Text('Remove "${recording.title}" from your local library?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      context.read<RecordingsBloc>().add(DeleteRecordingClip(recording.id));
    }
  }
}

Future<String?> showNameAudioDialog(
  BuildContext context, {
  required String initialName,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AudioNameDialog(
      dialogTitle: 'Name Voice Recording',
      initialName: initialName,
      hintText: 'e.g., Weekend Sale Intro',
      allowFallbackEmpty: true,
    ),
  );
}

class _AudioNameDialog extends StatefulWidget {
  final String dialogTitle;
  final String initialName;
  final String hintText;
  final bool allowFallbackEmpty;

  const _AudioNameDialog({
    required this.dialogTitle,
    required this.initialName,
    required this.hintText,
    required this.allowFallbackEmpty,
  });

  @override
  State<_AudioNameDialog> createState() => _AudioNameDialogState();
}

class _AudioNameDialogState extends State<_AudioNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.dialogTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Recording Name',
          hintText: widget.hintText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final clean = _controller.text.trim();
            final out = (clean.isEmpty && widget.allowFallbackEmpty)
                ? widget.initialName
                : clean;
            Navigator.of(context).pop(out);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
