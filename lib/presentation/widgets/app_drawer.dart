import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/theme/app_theme.dart';
import '../blocs/recordings/recordings_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../blocs/shell/shell_cubit.dart';
import '../pages/recordings_page.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final activeTab = context.select((ShellCubit c) => c.state.activeTab);
    final preflight = context.select((SettingsBloc b) => b.state.preflight);
    final settings = context.select((SettingsBloc b) => b.state.settings);

    return Drawer(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset(
                      'assets/logo.png',
                      height: 32,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '100% Offline Voice-Broadcast Dialer',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            _DrawerItem(
              icon: Icons.campaign_rounded,
              label: 'Campaigns',
              selected: activeTab == AppTab.campaigns,
              onTap: () {
                context.read<ShellCubit>().selectTab(AppTab.campaigns);
                Navigator.of(context).pop();
              },
            ),
            _DrawerItem(
              icon: Icons.history_rounded,
              label: 'Call Logs',
              selected: activeTab == AppTab.callLogs,
              onTap: () {
                context.read<ShellCubit>().selectTab(AppTab.callLogs);
                Navigator.of(context).pop();
              },
            ),
            _DrawerItem(
              icon: Icons.contacts_rounded,
              label: 'Catalog',
              selected: activeTab == AppTab.catalog,
              onTap: () {
                context.read<ShellCubit>().selectTab(AppTab.catalog);
                Navigator.of(context).pop();
              },
            ),
            _DrawerItem(
              icon: Icons.tune_rounded,
              label: 'Export & Settings',
              selected: activeTab == AppTab.settingsExport,
              onTap: () {
                context.read<ShellCubit>().selectTab(AppTab.settingsExport);
                Navigator.of(context).pop();
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Divider(),
            ),
            _DrawerItem(
              icon: Icons.mic_rounded,
              label:
                  'Voice Recordings (${context.select((RecordingsBloc b) => b.state.recordings.length)})',
              selected: false,
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const RecordingsPage()),
                );
              },
            ),
                    ],
                  ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DEVICE READINESS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _ReadinessRow(
                      icon: Icons.phone_android_rounded,
                      label: 'Default Phone App',
                      ok: preflight.isDefaultDialer,
                    ),
                    const SizedBox(height: 6),
                    _ReadinessRow(
                      icon: Icons.headset_mic_rounded,
                      label: settings.audioInjectionMode.label,
                      ok: preflight.wiredLoopbackConnected ||
                          settings.audioInjectionMode.wireValue ==
                              'SPEAKERPHONE',
                    ),
                    const SizedBox(height: 6),
                    _ReadinessRow(
                      icon: Icons.sim_card_rounded,
                      label: '${preflight.simSlots.length} Active SIM(s)',
                      ok: preflight.simSlots.isNotEmpty,
                    ),
                  ],
                ),
              ),
            ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: ListTile(
        selected: selected,
        selectedTileColor: AppColors.primarySoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(
          icon,
          color: selected
              ? AppColors.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? AppColors.primaryDark
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _ReadinessRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool ok;

  const _ReadinessRow({
    required this.icon,
    required this.label,
    required this.ok,
  });

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.success : AppColors.warning;
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ),
        Icon(
          ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          size: 15,
          color: color,
        ),
      ],
    );
  }
}
