import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../blocs/campaigns/campaigns_bloc.dart';
import '../blocs/contacts/contacts_bloc.dart';
import '../blocs/logs/logs_bloc.dart';
import '../blocs/recordings/recordings_bloc.dart';
import '../blocs/settings/settings_bloc.dart';
import '../blocs/shell/shell_cubit.dart';
import '../widgets/app_drawer.dart';
import '../widgets/global_campaign_banner.dart';
import 'call_logs_page.dart';
import 'campaign_detail_page.dart';
import 'campaigns_page.dart';
import 'catalog_page.dart';
import 'settings_export_page.dart';

class HomeShellPage extends StatefulWidget {
  final ServiceLocator locator;

  const HomeShellPage({super.key, required this.locator});

  @override
  State<HomeShellPage> createState() => _HomeShellPageState();
}

class _HomeShellPageState extends State<HomeShellPage>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _openCampaignSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    context.read<ContactsBloc>().add(const LoadContacts());
    context.read<RecordingsBloc>().add(const LoadRecordings());
    context.read<SettingsBloc>().add(const LoadSettingsAndPreflight());
    context.read<CampaignsBloc>().add(const LoadAndReconcileCampaigns());
    context.read<LogsBloc>().add(const LoadAllLogs());

    _openCampaignSub = widget.locator.nativeTelephonyRepository.openCampaignEvents
        .listen((campaignId) {
      if (!mounted) return;
      context.read<ShellCubit>().requestOpenCampaign(campaignId);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<SettingsBloc>().add(const RefreshPreflight());
      context.read<CampaignsBloc>().add(const LoadAndReconcileCampaigns());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _openCampaignSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = context.select((ShellCubit c) => c.state.activeTab);

    final title = switch (activeTab) {
      AppTab.campaigns => 'Campaigns',
      AppTab.callLogs => 'Call Logs',
      AppTab.catalog => 'Customer Catalog',
      AppTab.settingsExport => 'Export & Settings',
    };

    return MultiBlocListener(
      listeners: [
        BlocListener<CampaignsBloc, CampaignsState>(
          listenWhen: (prev, curr) => prev.logsRevision != curr.logsRevision,
          listener: (context, _) {
            context.read<LogsBloc>().add(const LoadAllLogs());
            context.read<ContactsBloc>().add(const LoadContacts());
          },
        ),
        BlocListener<ShellCubit, ShellState>(
          listenWhen: (prev, curr) =>
              curr.pendingOpenCampaignId != null &&
              prev.pendingOpenCampaignId != curr.pendingOpenCampaignId,
          listener: (context, shellState) {
            final id = shellState.pendingOpenCampaignId;
            if (id == null) return;
            context.read<ShellCubit>().consumeOpenCampaign();
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CampaignDetailPage(
                  campaignId: id,
                  locator: widget.locator,
                ),
              ),
            );
          },
        ),
      ],
      child: Scaffold(
        drawer: const AppDrawer(),
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Image.asset(
                  'assets/logo.png',
                  height: 20,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            GlobalCampaignBanner(locator: widget.locator),
            Expanded(
              child: IndexedStack(
                index: activeTab.index,
                children: [
                  CampaignsPage(locator: widget.locator),
                  const CallLogsPage(),
                  const CatalogPage(),
                  const SettingsExportPage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
