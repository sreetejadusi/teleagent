import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/app_settings_entity.dart';
import '../blocs/settings/settings_bloc.dart';

enum PreflightAction { cancel, proceed, switchToSpeakerphoneAndProceed }

/// Runs Pre-Flight checks for Default Phone App, required permissions, and
/// Wired TRRS Loopback cable detection before starting a campaign.
Future<PreflightAction> showCampaignPreflightDialog(BuildContext context) async {
  final settingsBloc = context.read<SettingsBloc>();
  settingsBloc.add(const RefreshPreflight());

  // Short settle for native platform channel
  await Future<void>.delayed(const Duration(milliseconds: 120));
  if (!context.mounted) return PreflightAction.cancel;

  final state = settingsBloc.state;
  final preflight = state.preflight;
  final mode = state.settings.audioInjectionMode;

  final needsRoleOrPerms =
      !preflight.isDefaultDialer || !preflight.hasRequiredPermissions;
  final missingLoopback =
      mode == AudioInjectionMode.wiredLoopback &&
          !preflight.wiredLoopbackConnected;

  if (!needsRoleOrPerms && !missingLoopback) {
    return PreflightAction.proceed;
  }

  final res = await showDialog<PreflightAction>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return BlocBuilder<SettingsBloc, SettingsState>(
        bloc: settingsBloc,
        builder: (ctx, liveState) {
          final p = liveState.preflight;
          final readyForDial =
              p.isDefaultDialer && p.hasRequiredPermissions;
          final isWiredMode =
              liveState.settings.audioInjectionMode ==
                  AudioInjectionMode.wiredLoopback;
          final cableMissing = isWiredMode && !p.wiredLoopbackConnected;

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Row(
              children: [
                Icon(
                  cableMissing && readyForDial
                      ? Icons.cable_rounded
                      : Icons.verified_user_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Pre-Flight Check',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CheckRow(
                    title: 'TeleAgent Permissions',
                    subtitle: p.hasRequiredPermissions
                        ? 'Phone, Audio & Notifications granted'
                        : 'Missing ${p.missingPermissions.length} required permissions',
                    ok: p.hasRequiredPermissions,
                    actionLabel: p.hasRequiredPermissions ? null : 'Grant',
                    onTap: () => settingsBloc
                        .add(const RequestAllPermissionsEvent()),
                  ),
                  const SizedBox(height: 10),
                  _CheckRow(
                    title: 'Default Phone App (ROLE_DIALER)',
                    subtitle: p.isDefaultDialer
                        ? 'Required for exact call pickup detection'
                        : 'Required so TeleAgent detects exact pickup',
                    ok: p.isDefaultDialer,
                    actionLabel: p.isDefaultDialer ? null : 'Set Default',
                    onTap: () => settingsBloc
                        .add(const RequestDefaultDialerRoleEvent()),
                  ),
                  if (isWiredMode) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.wiredLoopbackConnected
                            ? AppColors.successSoft
                            : AppColors.warningSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            p.wiredLoopbackConnected
                                ? Icons.check_circle_rounded
                                : Icons.warning_amber_rounded,
                            color: p.wiredLoopbackConnected
                                ? AppColors.success
                                : AppColors.warning,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p.wiredLoopbackConnected
                                  ? 'TRRS Loopback cable connected (${p.audioDeviceName ?? "Wired Headset"}).'
                                  : 'Loopback cable not detected — internal room mic will be used unless you plug in your TRRS loopback cable or switch to Speakerphone Mode.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                fontWeight: FontWeight.w500,
                                color: p.wiredLoopbackConnected
                                    ? AppColors.success
                                    : const Color(0xFF7A4100),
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
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(PreflightAction.cancel),
                child: const Text('Cancel'),
              ),
              if (cableMissing && readyForDial)
                OutlinedButton(
                  onPressed: () async {
                    final nextSettings = liveState.settings.copyWith(
                      audioInjectionMode: AudioInjectionMode.speakerphone,
                      calibratedGainPercent:
                          AppConstants.defaultSpeakerGainPercent,
                    );
                    settingsBloc.add(UpdateSettingsEvent(nextSettings));
                    await settingsBloc.stream.firstWhere(
                      (s) =>
                          s.settings.audioInjectionMode ==
                          AudioInjectionMode.speakerphone,
                    );
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(
                        PreflightAction.switchToSpeakerphoneAndProceed,
                      );
                    }
                  },
                  child: const Text('Switch to Speakerphone'),
                ),
              FilledButton(
                onPressed: readyForDial
                    ? () => Navigator.of(dialogContext)
                        .pop(PreflightAction.proceed)
                    : null,
                child: Text(
                  cableMissing ? 'Continue Anyway' : 'Start Campaign',
                ),
              ),
            ],
          );
        },
      );
    },
  );

  return res ?? PreflightAction.cancel;
}

class _CheckRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool ok;
  final String? actionLabel;
  final VoidCallback? onTap;

  const _CheckRow({
    required this.title,
    required this.subtitle,
    required this.ok,
    this.actionLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? AppColors.success : AppColors.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onTap != null) ...[
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
