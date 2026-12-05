import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/recording_entity.dart';
import '../../domain/entities/sim_slot_entity.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/contacts/contacts_bloc.dart';
import '../blocs/recordings/recordings_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../widgets/audio_recorder_sheet.dart';
import '../widgets/preflight_dialog.dart';

class CampaignWizardPage extends StatefulWidget {
  final ServiceLocator locator;

  const CampaignWizardPage({super.key, required this.locator});

  @override
  State<CampaignWizardPage> createState() => _CampaignWizardPageState();
}

class _CampaignWizardPageState extends State<CampaignWizardPage> {
  final _pageController = PageController();
  final _nameController = TextEditingController();
  final _contactSearchController = TextEditingController();
  final _customCooldownController = TextEditingController(text: '60');

  int _step = 0;
  String? _tagFilter;
  final Set<String> _selectedContactIds = {};
  RecordingEntity? _selectedRecording;
  int _selectedSimSlotIndex = 0;
  int _cooldownSeconds = 60;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsBloc>().state.settings;
    _selectedSimSlotIndex = settings.defaultSimSlot;
    _cooldownSeconds = settings.defaultCooldownSeconds;
    _customCooldownController.text = '$_cooldownSeconds';
    context.read<ContactsBloc>().add(const LoadContacts());
    context.read<RecordingsBloc>().add(const LoadRecordings());
    context.read<SettingsBloc>().add(const RefreshPreflight());
  }

  @override
  void dispose() {
    context.read<RecordingsBloc>().add(const StopRecordingPreview());
    _pageController.dispose();
    _nameController.dispose();
    _contactSearchController.dispose();
    _customCooldownController.dispose();
    super.dispose();
  }

  void _goToStep(int next) {
    setState(() => _step = next);
    _pageController.animateToPage(
      next,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    const stepTitles = [
      'Campaign Details',
      'Select Recipients',
      'Voice Recording',
      'SIM & Cooldown',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Voice Campaign'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: List.generate(4, (i) {
                    final active = i <= _step;
                    return Expanded(
                      child: Container(
                        height: 5,
                        margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.primary
                              : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Step ${_step + 1} of 4 • ${stepTitles[_step]}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    if (_selectedContactIds.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_selectedContactIds.length} selected',
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStep1Name(),
                _buildStep2Recipients(),
                _buildStep3Recording(),
                _buildStep4SimAndCooldown(),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                children: [
                  if (_step > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _goToStep(_step - 1),
                        child: const Text('Back'),
                      ),
                    ),
                  if (_step > 0) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: _step < 3
                        ? FilledButton(
                            onPressed: _canProceedFromCurrentStep()
                                ? () => _goToStep(_step + 1)
                                : null,
                            child: const Text('Continue'),
                          )
                        : FilledButton.icon(
                            onPressed: _canLaunchCampaign()
                                ? () => _launchCampaign(startImmediately: true)
                                : null,
                            icon: const Icon(Icons.rocket_launch_rounded),
                            label: const Text('Launch Campaign'),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _canProceedFromCurrentStep() {
    switch (_step) {
      case 0:
        return _nameController.text.trim().isNotEmpty;
      case 1:
        return _selectedContactIds.isNotEmpty;
      case 2:
        return _selectedRecording != null;
      default:
        return true;
    }
  }

  bool _canLaunchCampaign() {
    return _nameController.text.trim().isNotEmpty &&
        _selectedContactIds.isNotEmpty &&
        _selectedRecording != null &&
        _cooldownSeconds >= 0;
  }

  Widget _buildStep1Name() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Campaign Name',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Give this broadcast run a clear name for analytics & CSV exports.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'e.g., Friday Weekend Sale Update',
                    prefixIcon: Icon(Icons.campaign_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    'Weekend Offer Update',
                    'Appointment Reminder',
                    'Payment Follow-up',
                  ].map((preset) {
                    return ActionChip(
                      label: Text(preset),
                      onPressed: () {
                        setState(() {
                          _nameController.text = preset;
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2Recipients() {
    return BlocBuilder<ContactsBloc, ContactsState>(
      builder: (context, contactState) {
        final query = _contactSearchController.text.trim().toLowerCase();
        final visible = contactState.allContacts.where((c) {
          if (_tagFilter != null && !c.tags.contains(_tagFilter)) return false;
          if (query.isEmpty) return true;
          return c.name.toLowerCase().contains(query) ||
              c.phoneNumber.toLowerCase().contains(query) ||
              c.tags.any((t) => t.toLowerCase().contains(query));
        }).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _contactSearchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search contacts by name, phone, or tag...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _contactSearchController.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _contactSearchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            setState(() {
                              for (final c in visible) {
                                if (!c.isDnc) {
                                  _selectedContactIds.add(c.id);
                                }
                              }
                            });
                          },
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: const Text(
                            'Select All (Excluding DNC)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _selectedContactIds.isEmpty
                            ? null
                            : () => setState(() => _selectedContactIds.clear()),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                  if (contactState.availableTags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: const Text('All Tags'),
                              selected: _tagFilter == null,
                              onSelected: (_) =>
                                  setState(() => _tagFilter = null),
                            ),
                          ),
                          ...contactState.availableTags.map(
                            (tag) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(tag),
                                selected: _tagFilter == tag,
                                onSelected: (_) => setState(
                                  () => _tagFilter =
                                      _tagFilter == tag ? null : tag,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        contactState.allContacts.isEmpty
                            ? 'No contacts in Catalog yet. Add contacts first.'
                            : 'No contacts match your search.',
                        style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: visible.length,
                      itemBuilder: (context, idx) {
                        final c = visible[idx];
                        final checked = _selectedContactIds.contains(c.id);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: CheckboxListTile(
                            value: checked,
                            enabled: !c.isDnc,
                            activeColor: AppColors.primary,
                            onChanged: c.isDnc
                                ? null
                                : (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedContactIds.add(c.id);
                                      } else {
                                        _selectedContactIds.remove(c.id);
                                      }
                                    });
                                  },
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    c.displayName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      decoration: c.isDnc
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                                if (c.isDnc)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.dangerSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'DNC',
                                      style: TextStyle(
                                        color: AppColors.danger,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              '${PhoneNormalizer.formatDisplay(c.phoneNumber)}${c.tags.isNotEmpty ? ' • ${c.tags.join(', ')}' : ''}',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStep3Recording() {
    return BlocBuilder<RecordingsBloc, RecordingsState>(
      builder: (context, recState) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        shape: const RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(24)),
                        ),
                        builder: (_) => const AudioRecorderSheet(),
                      );
                    },
                    icon: const Icon(Icons.mic_rounded),
                    label: const Text('Record Fresh'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _importAudioFile(context),
                    icon: const Icon(Icons.audio_file_rounded),
                    label: const Text('Import Audio'),
                  ),
                ),
              ],
            ),
            if (recState.errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                recState.errorMessage!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'RECENT RECORDINGS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),
            if (recState.recordings.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.graphic_eq_rounded,
                        size: 36,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'No Voice Recordings Yet',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Record a voice clip with your mic or import an .mp3 / .wav / .m4a / .ogg file.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...recState.recordings.map((rec) {
                final selected = _selectedRecording?.id == rec.id;
                final isPlaying = recState.playingRecordingId == rec.id;
                final progress = isPlaying && recState.previewTotalMs > 0
                    ? (recState.previewPlayedMs / recState.previewTotalMs)
                        .clamp(0.0, 1.0)
                    : 0.0;

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: selected
                          ? AppColors.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => _selectedRecording = rec),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              IconButton.filledTonal(
                                onPressed: () => context
                                    .read<RecordingsBloc>()
                                    .add(PlayRecordingPreview(rec)),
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
                                      rec.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${DurationFormatter.mmssFromMs(rec.durationMs)} (${rec.durationSeconds.toStringAsFixed(1)}s) • ${rec.source == RecordingSource.mic ? 'Mic Recording' : 'Imported'}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                selected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: selected
                                    ? AppColors.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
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
              }),
          ],
        );
      },
    );
  }

  Widget _buildStep4SimAndCooldown() {
    final preflight = context.select((SettingsBloc b) => b.state.preflight);
    final sims = preflight.simSlots;
    final presets = [30, 60, 120, 300];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Outgoing SIM Slot',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                ),
                const SizedBox(height: 10),
                if (sims.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.sim_card_outlined, color: AppColors.primary),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'SIM 1 (Default) — Grant Phone State permission to display carrier details.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  RadioGroup<int>(
                    groupValue: _selectedSimSlotIndex,
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedSimSlotIndex = v);
                    },
                    child: Column(
                      children: sims
                          .map(
                            (sim) => RadioListTile<int>(
                              value: sim.slotIndex,
                              activeColor: AppColors.primary,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                sim.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                sim.number.isNotEmpty
                                    ? PhoneNormalizer.formatDisplay(sim.number)
                                    : 'Slot ${sim.slotIndex + 1}',
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cooldown Timer Between Calls',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mandatory cool-off pause after each call before dialing the next contact.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: presets.map((sec) {
                    return ChoiceChip(
                      label: Text(DurationFormatter.humanSeconds(sec)),
                      selected: _cooldownSeconds == sec,
                      onSelected: (_) {
                        setState(() {
                          _cooldownSeconds = sec;
                          _customCooldownController.text = '$sec';
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _customCooldownController,
                  keyboardType: TextInputType.number,
                  onChanged: (val) {
                    final parsed = int.tryParse(val.trim());
                    if (parsed != null && parsed >= 0) {
                      setState(() => _cooldownSeconds = parsed);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Custom Cooldown (seconds)',
                    suffixText: 'sec',
                    prefixIcon: Icon(Icons.hourglass_bottom_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: AppColors.primarySoft.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Campaign Summary',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Name: ${_nameController.text.trim()}'),
                Text('Recipients: ${_selectedContactIds.length} contacts'),
                Text(
                  'Voice Clip: ${_selectedRecording?.title ?? '-'} (${DurationFormatter.mmssFromMs(_selectedRecording?.durationMs ?? 0)})',
                ),
                Text(
                  'Cooldown: ${DurationFormatter.humanSeconds(_cooldownSeconds)}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _canLaunchCampaign()
              ? () => _launchCampaign(startImmediately: false)
              : null,
          child: const Text('Save as Draft Instead'),
        ),
      ],
    );
  }

  Future<void> _importAudioFile(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'm4a', 'ogg', 'aac'],
    );
    final file = result?.files.firstOrNull;
    if (file == null || file.path == null || !context.mounted) return;

    final baseName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    context.read<RecordingsBloc>().add(
          ImportAudioClip(
            sourcePath: file.path!,
            title: baseName,
          ),
        );
  }

  Future<void> _launchCampaign({required bool startImmediately}) async {
    final rec = _selectedRecording;
    if (rec == null) return;

    if (startImmediately) {
      final action = await showCampaignPreflightDialog(context);
      if (!mounted || action == PreflightAction.cancel) return;
    }

    final sims = context.read<SettingsBloc>().state.preflight.simSlots;
    final selectedSim = sims.firstWhere(
      (s) => s.slotIndex == _selectedSimSlotIndex,
      orElse: () => SimSlotEntity(
        subscriptionId: 0,
        slotIndex: _selectedSimSlotIndex,
        displayName: 'SIM ${_selectedSimSlotIndex + 1}',
        carrierName: 'SIM ${_selectedSimSlotIndex + 1}',
        number: '',
      ),
    );

    context.read<CampaignsBloc>().add(
          CreateAndStartCampaign(
            name: _nameController.text.trim(),
            targetContactIds: _selectedContactIds.toList(),
            recording: rec,
            simSlot: selectedSim,
            cooldownSeconds: _cooldownSeconds,
            startImmediately: startImmediately,
          ),
        );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }
}
