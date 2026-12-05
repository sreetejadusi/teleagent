import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/duration_formatter.dart';
import '../../domain/entities/app_settings_entity.dart';
import '../blocs/recordings/recordings_bloc.dart';
import '../blocs/settings/settings_bloc.dart';

class SettingsExportPage extends StatelessWidget {
  const SettingsExportPage({super.key});

  @override
  Widget build(BuildContext context) {
    final recordings = context.select((RecordingsBloc b) => b.state.recordings);

    return BlocConsumer<SettingsBloc, SettingsState>(
      listener: (context, state) {
        if (state.statusMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.statusMessage!)),
          );
          context.read<SettingsBloc>().add(const ClearSettingsMessage());
        }
      },
      builder: (context, state) {
        final s = state.settings;
        final p = state.preflight;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
          children: [
            // Default Phone App & Permissions Status Banner
            _PermissionStatusBanner(
              isDefaultDialer: p.isDefaultDialer,
              hasPermissions: p.hasRequiredPermissions,
              isBatteryExempt: p.isIgnoringBatteryOptimizations,
              onRequestPermissions: () => context
                  .read<SettingsBloc>()
                  .add(const RequestAllPermissionsEvent()),
              onRequestDialer: () => context
                  .read<SettingsBloc>()
                  .add(const RequestDefaultDialerRoleEvent()),
              onRequestBattery: () => context
                  .read<SettingsBloc>()
                  .add(const RequestBatteryOptimizationEvent()),
            ),
            const SizedBox(height: 16),

            // Audio Injection Configuration
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Audio Injection Mode',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: p.wiredLoopbackConnected
                                ? AppColors.successSoft
                                : AppColors.neutralSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            p.wiredLoopbackConnected
                                ? 'TRRS Plugged In'
                                : 'No Cable Detected',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.wiredLoopbackConnected
                                  ? AppColors.success
                                  : AppColors.neutral,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<AudioInjectionMode>(
                      segments: const [
                        ButtonSegment(
                          value: AudioInjectionMode.wiredLoopback,
                          icon: Icon(Icons.cable_rounded),
                          label: Text('Wired Loopback'),
                        ),
                        ButtonSegment(
                          value: AudioInjectionMode.speakerphone,
                          icon: Icon(Icons.volume_up_rounded),
                          label: Text('Speakerphone'),
                        ),
                      ],
                      selected: {s.audioInjectionMode},
                      onSelectionChanged: (sel) {
                        final mode = sel.first;
                        final suggestedGain =
                            mode == AudioInjectionMode.wiredLoopback
                                ? AppConstants.defaultWiredGainPercent
                                : AppConstants.defaultSpeakerGainPercent;
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(
                                  audioInjectionMode: mode,
                                  calibratedGainPercent: suggestedGain,
                                ),
                              ),
                            );
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Calibrated Playback Gain',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${s.calibratedGainPercent}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: s.calibratedGainPercent.toDouble(),
                      min: 5,
                      max: 100,
                      divisions: 19,
                      activeColor: AppColors.primary,
                      onChanged: (v) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(calibratedGainPercent: v.round()),
                              ),
                            );
                      },
                    ),
                    Text(
                      'TeleAgent automatically locks STREAM_MUSIC volume (45% Wired / 85% Speakerphone), forces Mono downmix + Speech Clarity EQ, and restores your phone volumes when paused or done.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () {
                              final samplePath = recordings.firstOrNull?.filePath;
                              context.read<SettingsBloc>().add(
                                    TestLoopbackAudioEvent(
                                      filePath: samplePath,
                                    ),
                                  );
                            },
                            icon: Icon(
                              state.isTestingAudio
                                  ? Icons.stop_rounded
                                  : Icons.hearing_rounded,
                            ),
                            label: Text(
                              state.isTestingAudio
                                  ? 'Stop Clarity Test'
                                  : 'Test Loopback Clarity',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Quiet Background Run (Mute Downlink)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Mutes customer voice out loud by default; toggle live monitor anytime.',
                      ),
                      value: s.isMutedByDefault,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(isMutedByDefault: v),
                              ),
                            );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Dialer Timing & SIM Defaults
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dialer Timers & SIM Default',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Default Cooldown Between Calls',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          DurationFormatter.humanSeconds(
                            s.defaultCooldownSeconds,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: s.defaultCooldownSeconds.toDouble().clamp(10, 300),
                      min: 10,
                      max: 300,
                      divisions: 29,
                      activeColor: AppColors.primary,
                      onChanged: (v) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(defaultCooldownSeconds: v.round()),
                              ),
                            );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Max Ring Timeout',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${s.maxRingTimeoutSeconds}s',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: s.maxRingTimeoutSeconds.toDouble().clamp(20, 45),
                      min: 20,
                      max: 45,
                      divisions: 5,
                      activeColor: AppColors.primary,
                      onChanged: (v) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(maxRingTimeoutSeconds: v.round()),
                              ),
                            );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Hangup Delay After Audio Ends',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${(s.hangupDelayMs / 1000).toStringAsFixed(1)}s',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: s.hangupDelayMs.toDouble().clamp(0, 3000),
                      min: 0,
                      max: 3000,
                      divisions: 6,
                      activeColor: AppColors.primary,
                      onChanged: (v) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(hangupDelayMs: v.round()),
                              ),
                            );
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Default Outgoing SIM',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('SIM 1')),
                        ButtonSegment(value: 1, label: Text('SIM 2')),
                      ],
                      selected: {s.defaultSimSlot.clamp(0, 1)},
                      onSelectionChanged: (sel) {
                        context.read<SettingsBloc>().add(
                              UpdateSettingsEvent(
                                s.copyWith(defaultSimSlot: sel.first),
                              ),
                            );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // One-Tap Export Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'One-Tap Offline Data Export',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Export local Hive call records, campaign breakdown, and customer catalog via Android Share Sheet.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: state.isExporting
                          ? null
                          : () => context
                              .read<SettingsBloc>()
                              .add(const ExportBundleZipEvent()),
                      icon: const Icon(Icons.folder_zip_rounded),
                      label: const Text('Export Full Bundle (.ZIP)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: state.isExporting
                                ? null
                                : () => context
                                    .read<SettingsBloc>()
                                    .add(const ExportAllCallLogsEvent()),
                            icon: const Icon(Icons.table_chart_outlined),
                            label: const Text('All Call Logs'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: state.isExporting
                                ? null
                                : () => context
                                    .read<SettingsBloc>()
                                    .add(const ExportCatalogBackupEvent()),
                            icon: const Icon(Icons.contacts_outlined),
                            label: const Text('Catalog Backup'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PermissionStatusBanner extends StatelessWidget {
  final bool isDefaultDialer;
  final bool hasPermissions;
  final bool isBatteryExempt;
  final VoidCallback onRequestPermissions;
  final VoidCallback onRequestDialer;
  final VoidCallback onRequestBattery;

  const _PermissionStatusBanner({
    required this.isDefaultDialer,
    required this.hasPermissions,
    required this.isBatteryExempt,
    required this.onRequestPermissions,
    required this.onRequestDialer,
    required this.onRequestBattery,
  });

  @override
  Widget build(BuildContext context) {
    final allReady = isDefaultDialer && hasPermissions && isBatteryExempt;

    return Card(
      color: allReady ? AppColors.successSoft : AppColors.primarySoft,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  allReady
                      ? Icons.verified_rounded
                      : Icons.admin_panel_settings_rounded,
                  color: allReady ? AppColors.success : AppColors.primaryDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    allReady
                        ? 'System Role & Background Survival Active'
                        : 'Phone Role & Background Permissions',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color:
                          allReady ? AppColors.success : AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _BannerRow(
              label: 'Default Phone App (InCallService)',
              ok: isDefaultDialer,
              btnLabel: 'Set Default',
              onTap: onRequestDialer,
            ),
            const SizedBox(height: 6),
            _BannerRow(
              label: 'Call, Phone State, Audio & Notifications',
              ok: hasPermissions,
              btnLabel: 'Grant',
              onTap: onRequestPermissions,
            ),
            const SizedBox(height: 6),
            _BannerRow(
              label: 'Unrestricted Background Battery',
              ok: isBatteryExempt,
              btnLabel: 'Allow',
              onTap: onRequestBattery,
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerRow extends StatelessWidget {
  final String label;
  final bool ok;
  final String btnLabel;
  final VoidCallback onTap;

  const _BannerRow({
    required this.label,
    required this.ok,
    required this.btnLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 17,
          color: ok ? AppColors.success : AppColors.primaryDark,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        if (!ok)
          TextButton(
            onPressed: onTap,
            child: Text(btnLabel),
          ),
      ],
    );
  }
}
